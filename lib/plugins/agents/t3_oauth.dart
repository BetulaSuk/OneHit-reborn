import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'win_process.dart';

const _scope = 'orchestration:read';

class T3Token {
  const T3Token(this.accessToken, this.expiresAt, this.clientId, this.origin);

  final String accessToken, clientId;
  final DateTime expiresAt;
  final Uri origin;

  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'expires_at': expiresAt.toIso8601String(),
    'client_id': clientId,
    'origin': origin.toString(),
  };

  static T3Token? decode(Object? json) {
    if (json case {
      'access_token': final String token,
      'expires_at': final String expiry,
      'client_id': final String id,
      'origin': final String origin,
    }) {
      final date = DateTime.tryParse(expiry);
      final uri = t3Origin(origin);
      if (_validToken(token) && id.isNotEmpty && date != null && uri != null) {
        return T3Token(token, date, id, uri);
      }
    }
    return null;
  }
}

Uri? t3Origin(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      !{'127.0.0.1', '::1', 'localhost'}.contains(uri.host) ||
      !uri.hasPort ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return Uri.parse(uri.origin);
}

bool _validToken(String token) =>
    token.isNotEmpty && !RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(token);

HttpClient t3HttpClient() => HttpClient()..findProxy = (_) => 'DIRECT';

class T3BrowserFailure implements Exception {
  const T3BrowserFailure();
}

class T3OAuth {
  T3OAuth(this.origin, this.launchBrowser);

  final Uri origin;
  final Future<void> Function(Uri) launchBrowser;
  final _client = t3HttpClient();
  final _callback = Completer<String?>();
  HttpServer? _listener;
  bool _closed = false;

  static Future<void> openBrowser(Uri url) async {
    openWindowsUrl(url);
  }

  Future<T3Token?> connect(Duration timeout) async {
    try {
      return await _connect().timeout(timeout);
    } finally {
      await close();
    }
  }

  Future<T3Token?> _connect() async {
    final resource = origin.resolve('/mcp');
    final protected = await _json(
      origin.resolve('/.well-known/oauth-protected-resource/mcp'),
    );
    final servers = protected['authorization_servers'];
    final scopes = protected['scopes_supported'];
    if (protected['resource'] != resource.toString() ||
        servers is! List ||
        !servers.contains(origin.toString()) ||
        scopes is! List ||
        !scopes.contains(_scope)) {
      throw const FormatException('Invalid T3 protected resource');
    }
    final metadata = await _metadata();
    final authorize = _endpoint(metadata, 'authorization_endpoint');
    final register = _endpoint(metadata, 'registration_endpoint');
    final token = _endpoint(metadata, 'token_endpoint');
    final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    if (_closed) {
      await listener.close(force: true);
      return null;
    }
    _listener = listener;
    final redirect = Uri.http('127.0.0.1:${listener.port}', '/t3/callback');
    final registry = await _json(
      register,
      json: {
        'client_name': 'OneHit',
        'redirect_uris': [redirect.toString()],
        'grant_types': ['authorization_code'],
        'response_types': ['code'],
        'token_endpoint_auth_method': 'none',
        'scope': _scope,
      },
    );
    final clientId = registry['client_id'];
    if (clientId is! String || clientId.isEmpty) {
      throw const FormatException('No T3 client ID');
    }
    final state = _random();
    final verifier = _random();
    listener.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.text;
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      final query = request.uri.queryParametersAll;
      String? single(String key) =>
          query[key]?.length == 1 ? query[key]!.single : null;
      if (request.method != 'GET' ||
          request.uri.path != redirect.path ||
          request.headers.value(HttpHeaders.hostHeader) != redirect.authority ||
          single('state') != state ||
          single('iss') != metadata['issuer'] ||
          _callback.isCompleted) {
        response.statusCode = 400;
        response.write('Invalid callback.');
      } else {
        final code = single('code');
        _callback.complete(
          code != null && code.isNotEmpty && !query.containsKey('error')
              ? code
              : null,
        );
        response.write('You can close this tab and return to OneHit.');
      }
      try {
        await response.close();
      } on IOException {
        // The browser may have already closed the tab.
      }
    });
    if (_closed) return null;
    final url = authorize.replace(
      queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirect.toString(),
        'scope': _scope,
        'resource': resource.toString(),
        'state': state,
        'code_challenge': _b64(sha256.convert(ascii.encode(verifier)).bytes),
        'code_challenge_method': 'S256',
      },
    );
    try {
      await launchBrowser(url);
    } on Exception {
      throw const T3BrowserFailure();
    }
    final code = await _callback.future;
    if (code == null || _closed) return null;
    final issued = await _json(
      token,
      form: {
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirect.toString(),
        'client_id': clientId,
        'code_verifier': verifier,
        'resource': resource.toString(),
      },
    );
    final credential = issued['access_token'];
    final seconds = issued['expires_in'];
    if (credential is! String ||
        !_validToken(credential) ||
        (issued['token_type'] as String?)?.toLowerCase() != 'bearer' ||
        issued['scope'] != _scope ||
        seconds is! int ||
        seconds <= 0) {
      throw const FormatException('Invalid T3 read-only token response');
    }
    return T3Token(
      credential,
      DateTime.now().toUtc().add(Duration(seconds: min(seconds, 2592000))),
      clientId,
      origin,
    );
  }

  Future<void> revoke(T3Token token) async {
    try {
      await _revoke(token).timeout(const Duration(seconds: 10));
    } finally {
      await close();
    }
  }

  Future<void> _revoke(T3Token token) async {
    final metadata = await _metadata();
    await _json(
      _endpoint(metadata, 'revocation_endpoint'),
      form: {
        'token': token.accessToken,
        'client_id': token.clientId,
        'token_type_hint': 'access_token',
      },
    );
  }

  Future<Map> _metadata() async {
    final metadata = await _json(
      origin.resolve('/.well-known/oauth-authorization-server'),
    );
    if (metadata['issuer'] != origin.toString()) {
      throw const FormatException('Invalid T3 issuer');
    }
    return metadata;
  }

  Uri _endpoint(Map metadata, String key) {
    final value = metadata[key];
    final uri = value is String ? origin.resolve(value) : null;
    if (uri == null ||
        !uri.hasAuthority ||
        uri.origin != origin.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const FormatException('Invalid T3 OAuth endpoint');
    }
    return uri;
  }

  Future<Map> _json(
    Uri uri, {
    Map<String, Object?>? json,
    Map<String, String>? form,
  }) async {
    final request = await _client.openUrl(
      json == null && form == null ? 'GET' : 'POST',
      uri,
    );
    request.followRedirects = false;
    if (json != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(json)));
    } else if (form != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      request.write(Uri(queryParameters: form).query);
    }
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const HttpException('T3 OAuth request was refused');
    }
    final body = await utf8.decoder.bind(response).join();
    final decoded = body.isEmpty ? {} : jsonDecode(body);
    if (decoded is! Map) {
      throw const FormatException('Invalid T3 OAuth response');
    }
    return decoded;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (!_callback.isCompleted) _callback.complete(null);
    _client.close(force: true);
    await _listener?.close(force: true);
  }

  static String _random() {
    final random = Random.secure();
    return _b64(List.generate(32, (_) => random.nextInt(256)));
  }

  static String _b64(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');
}
