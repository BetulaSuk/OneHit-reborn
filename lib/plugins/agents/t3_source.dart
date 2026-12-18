import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'agent_session.dart';
import 'agent_strings.dart';
import 'monitor.dart';
import 'parsers.dart';
import 't3_oauth.dart';
import 'win_process.dart';

class T3Source implements AgentSource {
  T3Source(
    this.home,
    this.dataDir, {
    this.processStart = windowsProcessStart,
    this.launchBrowser = T3OAuth.openBrowser,
    this.connectTimeout = const Duration(minutes: 5),
  });

  final Directory home;
  final Directory Function() dataDir;
  final String? Function(int) processStart;
  final Future<void> Function(Uri) launchBrowser;
  final Duration connectTimeout;
  String? _session;
  String? _protocolVersion;
  (Uri, int, String)? _server;
  var _rpcId = 0;
  var _generation = 0;
  bool _allowConnect = false;
  bool _rejected = false;
  bool _browserFailed = false;
  bool _historyDenied = false;
  final _history = <String, ((Object?, Object?, Object?, String?), String)>{};
  T3OAuth? _connecting;
  bool get connecting => _connecting != null;
  File get _cache => File.fromUri(dataDir().uri.resolve('t3-token.json'));

  @override
  String get id => 't3';
  @override
  Duration get interval => const Duration(seconds: 5);

  void activate() {
    _allowConnect = true;
    _rejected = false;
    _browserFailed = false;
    _historyDenied = false;
  }

  Future<void> pause() async {
    _generation++;
    _allowConnect = false;
    _session = null;
    _history.clear();
    await _connecting?.close();
  }

  Future<void> disconnect() async {
    final paused = pause();
    try {
      final file = _cache;
      final token = _loadToken(file);
      if (file.existsSync()) file.deleteSync();
      await paused;
      if (token != null) await _revoke(token);
    } on Exception {
      // The local token is removed even when the server is unreachable.
    }
  }

  Future<void> _revoke(T3Token token) async {
    try {
      await T3OAuth(token.origin, launchBrowser).revoke(token);
    } on Exception {
      // No credential material belongs in logs or source notes.
    }
  }

  @override
  Future<SourcePoll> poll() async {
    final generation = _generation;
    try {
      return await _poll(generation);
    } on T3BrowserFailure {
      if (generation == _generation) _browserFailed = true;
      return const SourcePoll.unavailable(SourceIssue.browser);
    } on _McpFailure catch (e) {
      if (e.status == 401 && generation == _generation) _rejected = true;
      return SourcePoll.unavailable(
        e.status == 401 || e.denied
            ? SourceIssue.t3Refused
            : SourceIssue.t3Response,
      );
    } on IOException {
      return const SourcePoll.unavailable(SourceIssue.t3Unreachable);
    } on TimeoutException {
      return const SourcePoll.unavailable(SourceIssue.t3Unreachable);
    } on Exception {
      // Raw exceptions can contain credentials or thread content.
      return const SourcePoll.unavailable(SourceIssue.t3Response);
    }
  }

  Future<SourcePoll> _poll(int generation) async {
    if (_browserFailed) {
      return const SourcePoll.unavailable(SourceIssue.browser);
    }
    final override = Platform.environment['T3CODE_HOME'];
    final root = override == null || override.isEmpty
        ? home.uri.resolve('.t3/')
        : Directory(override).uri;
    final runtime = File.fromUri(root.resolve('userdata/server-runtime.json'));
    if (!await runtime.exists()) {
      return const SourcePoll.unavailable(SourceIssue.t3Unreachable);
    }
    final json = jsonDecode(await runtime.readAsString());
    if (json is! Map || json['origin'] is! String || json['pid'] is! int) {
      return const SourcePoll.unavailable(SourceIssue.t3Response);
    }
    final pid = json['pid'] as int;
    final start = processStart(pid);
    if (start == null || generation != _generation) {
      return const SourcePoll.unavailable(SourceIssue.t3Unreachable);
    }
    final origin = t3Origin(json['origin'] as String);
    if (origin == null) {
      return const SourcePoll.unavailable(SourceIssue.t3Response);
    }
    final uri = origin.resolve('/mcp');
    final server = (uri, pid, start);
    if (_server != server) {
      _server = server;
      _session = null;
      _historyDenied = false;
      _history.clear();
    }
    if (_rejected) return const SourcePoll.unavailable(SourceIssue.t3Refused);
    final file = _cache;
    var token = _loadToken(file);
    final connect = _allowConnect;
    _allowConnect = false;
    if (token == null ||
        token.origin != origin ||
        !token.expiresAt.isAfter(DateTime.now())) {
      if (!connect) return const SourcePoll.unavailable(SourceIssue.expired);
      token = await _connect(origin, file, generation);
      if (token == null || generation != _generation) {
        return const SourcePoll.unavailable(SourceIssue.auth);
      }
    }
    final client = t3HttpClient();
    Future<SourcePoll> threads() async {
      try {
        return await _threads(client, uri, token!.accessToken);
      } on _McpFailure catch (error) {
        if (!error.expired || _session == null || generation != _generation) {
          rethrow;
        }
        _session = null;
        return _threads(client, uri, token!.accessToken);
      }
    }

    try {
      return await threads().timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }

  T3Token? _loadToken(File file) {
    try {
      return file.existsSync()
          ? T3Token.decode(jsonDecode(file.readAsStringSync()))
          : null;
    } on FormatException {
      return null;
    }
  }

  Future<T3Token?> _connect(Uri origin, File file, int generation) async {
    final oauth = _connecting = T3OAuth(origin, launchBrowser);
    T3Token? token;
    try {
      token = await oauth.connect(connectTimeout);
      if (token == null) return null;
      if (generation != _generation) {
        await _revoke(token);
        return null;
      }
      final temp = File('${file.path}.tmp');
      try {
        temp.writeAsStringSync(jsonEncode(token.toJson()), flush: true);
        temp.renameSync(file.path);
      } finally {
        if (temp.existsSync()) temp.deleteSync();
      }
      return token;
    } on T3BrowserFailure {
      rethrow;
    } on Exception {
      if (token != null) await _revoke(token);
      return null;
    } finally {
      _connecting = null;
    }
  }

  Future<SourcePoll> _threads(HttpClient client, Uri uri, String token) async {
    if (_session == null) {
      final initialized = await _rpc(client, uri, token, 'initialize', {
        'protocolVersion': '2025-03-26',
        'capabilities': {},
        'clientInfo': {'name': 'OneHit', 'version': '1'},
      });
      final version = initialized.$1['protocolVersion'];
      if (version != '2025-03-26' &&
          version != '2025-06-18' &&
          version != '2025-11-25') {
        throw const FormatException('Unsupported MCP protocol version');
      }
      _protocolVersion = version as String;
      _session = initialized.$2;
      try {
        await _rpc(
          client,
          uri,
          token,
          'notifications/initialized',
          {},
          notification: true,
        );
      } on Exception {
        _session = null;
        rethrow;
      }
    }
    final sessions = <AgentSession>[];
    // Keep child identities for deduplication without querying their messages.
    final children = <AgentSession>[];
    final cursors = <Object>{};
    Object? cursor;
    var questionsDenied = false;
    SourceIssue? historyIssue;
    do {
      final page = await _tool(client, uri, token, 't3_thread_list', {
        'allProjects': true,
        'limit': 100,
        'cursor': ?cursor,
      });
      final threads = page['threads'];
      if (threads is! List) {
        throw const FormatException('Missing T3 thread list');
      }
      for (final thread in threads) {
        final parsed = parseT3(thread, children: children);
        if (parsed == null) continue;
        var session = parsed;
        if (!questionsDenied &&
            (session.state == AgentState.working ||
                session.state == AgentState.waiting)) {
          try {
            final reply = await _tool(
              client,
              uri,
              token,
              't3_pending_request',
              {'action': 'list', 'threadId': session.id},
            );
            final requests = reply['requestIds'];
            if (requests is! List || requests.any((id) => id is! String)) {
              throw const FormatException('Invalid T3 pending requests');
            }
            if (requests.isNotEmpty) {
              final ids = requests.cast<String>().toList()..sort();
              final condition = sha256.convert(utf8.encode(jsonEncode(ids)));
              session = session.withState(
                AgentState.waiting,
                condition: '$condition',
              );
            }
          } on _McpFailure catch (error) {
            if (!error.denied) rethrow;
            questionsDenied = true;
          }
        }
        switch (session.state) {
          case AgentState.waiting:
          case AgentState.done:
          case AgentState.stopped:
          case AgentState.error:
            if (thread is Map && !_historyDenied) {
              try {
                final conclusion = await _conclusion(
                  client,
                  uri,
                  token,
                  session,
                  thread,
                );
                session = session.withState(
                  session.state,
                  conclusion: conclusion,
                );
              } on _McpFailure catch (error) {
                if (error.expired || error.status == 401) rethrow;
                if (error.denied) {
                  _historyDenied = true;
                } else {
                  historyIssue = SourceIssue.t3Response;
                }
              } on FormatException {
                historyIssue = SourceIssue.t3Response;
              }
            }
          default:
            _history.remove(session.id);
        }
        sessions.add(session);
      }
      final next = page['nextCursor'];
      cursor = next is int && next >= 0 || next is String && next.isNotEmpty
          ? next
          : null;
      if (cursor != null && !cursors.add(cursor)) {
        throw const FormatException('Repeated T3 cursor');
      }
    } while (cursor != null);
    final visible = sessions.map((session) => session.id).toSet();
    _history.removeWhere((id, _) => !visible.contains(id));
    return SourcePoll(
      [
        for (final session in sessions)
          if (questionsDenied && session.state == AgentState.waiting)
            session.withState(AgentState.working)
          else
            session,
      ],
      children: children,
      issue: questionsDenied
          ? SourceIssue.questions
          : (historyIssue ?? (_historyDenied ? SourceIssue.t3History : null)),
    );
  }

  Future<String> _conclusion(
    HttpClient client,
    Uri uri,
    String token,
    AgentSession session,
    Map thread,
  ) async {
    final revision = (
      thread['updatedAt'],
      thread['itemCount'],
      thread['latestRunId'],
      session.condition,
    );
    final cached = _history[session.id];
    if (revision.$1 is String && cached?.$1 == revision) return cached!.$2;
    // shortcut: only the newest 20 messages; paginate if older replies are needed.
    final page = await _tool(client, uri, token, 't3_thread_read', {
      'threadId': session.id,
      'view': 'messages',
      'limit': 20,
      'runLimit': 1,
      'maxCharsPerItem': 2048,
    });
    final items = page['items'];
    if (items is! List) throw const FormatException('Missing T3 history items');
    final conclusion = parseT3Conclusion(items);
    _history[session.id] = (revision, conclusion);
    return conclusion;
  }

  Future<Map> _tool(
    HttpClient client,
    Uri uri,
    String token,
    String name,
    Map arguments,
  ) async {
    final (result, _) = await _rpc(client, uri, token, 'tools/call', {
      'name': name,
      'arguments': arguments,
    });
    if (result['isError'] == true) {
      throw _McpFailure(message: jsonEncode(result['content']));
    }
    final data = result['structuredContent'];
    if (data is Map) return data;
    final content = result['content'];
    if (content is List) {
      for (final part in content) {
        if (part is Map && part['type'] == 'text' && part['text'] is String) {
          final decoded = jsonDecode(part['text'] as String);
          if (decoded is Map) return decoded;
        }
      }
    }
    throw const FormatException('Missing T3 tool result');
  }

  Future<(Map, String?)> _rpc(
    HttpClient client,
    Uri uri,
    String token,
    String method,
    Map params, {
    bool notification = false,
  }) async {
    final id = ++_rpcId;
    final request = await client.postUrl(uri);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set(HttpHeaders.acceptHeader, 'application/json, text/event-stream')
      ..set(HttpHeaders.contentTypeHeader, 'application/json');
    if (_session case final session?) {
      request.headers.set('Mcp-Session-Id', session);
    }
    final version = _protocolVersion;
    if (method != 'initialize' && version != null) {
      request.headers.set('MCP-Protocol-Version', version);
    }
    request.write(
      jsonEncode({
        'jsonrpc': '2.0',
        'method': method,
        'params': params,
        if (!notification) 'id': id,
      }),
    );
    final response = await request.close();
    final stream = response.transform(utf8.decoder);
    if (response.statusCode >= 400) {
      throw _McpFailure(
        status: response.statusCode,
        message: await stream.join(),
      );
    }
    if (notification) {
      await response.drain<void>();
      return ({}, null);
    }
    Object? envelope;
    if (response.headers.contentType?.mimeType == 'text/event-stream') {
      final data = <String>[];
      await for (final line in stream.transform(const LineSplitter())) {
        if (line.startsWith('data:')) data.add(line.substring(5).trimLeft());
        if (line.isNotEmpty || data.isEmpty) continue;
        final event = jsonDecode(data.join('\n'));
        data.clear();
        if (event is Map && event['id'] == id) {
          envelope = event;
          break;
        }
      }
      if (envelope == null && data.isNotEmpty) {
        envelope = jsonDecode(data.join('\n'));
      }
    } else {
      envelope = jsonDecode(await stream.join());
    }
    if (envelope is Map && envelope['id'] == id) {
      final error = envelope['error'];
      if (error is Map) throw _McpFailure(message: '${error['message']}');
      final result = envelope['result'];
      if (result is Map) {
        return (result, response.headers.value('Mcp-Session-Id'));
      }
    }
    throw const FormatException('Invalid T3 response');
  }
}

class _McpFailure implements Exception {
  const _McpFailure({this.status, this.message = ''});
  final int? status;
  final String message;
  bool get expired =>
      status == 404 ||
      RegExp(
        r'session.*(expir|invalid|not found)',
        caseSensitive: false,
      ).hasMatch(message);
  bool get denied =>
      status == 403 ||
      RegExp(
        r'forbidden|permission|scope|not authorized|capability_denied',
        caseSensitive: false,
      ).hasMatch(message);
}
