import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'agent_session.dart';
import 'agent_strings.dart';
import 'monitor.dart';
import 'parsers.dart';
import 'win_process.dart';

const _tailLimit = 64 * 1024;

Future<(String, bool)> _readTail(RandomAccessFile reader, int size) async {
  final start = size > _tailLimit ? size - _tailLimit : 0;
  await reader.setPosition(start);
  return (
    utf8.decode(await reader.read(_tailLimit), allowMalformed: true),
    start > 0,
  );
}

class ClaudeSource implements AgentSource {
  ClaudeSource(this.home, {this.processStart = windowsProcessStart});
  final Directory home;
  final String? Function(int) processStart;
  final _transcripts = <String, (int, String, String)>{};

  File? _transcript(AgentSession session) {
    if (session.cwd.isEmpty ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(session.id)) {
      return null;
    }
    final folder = session.cwd.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '-');
    return File.fromUri(
      home.uri.resolve('.claude/projects/$folder/${session.id}.jsonl'),
    );
  }

  Future<String> _conclusion(File file, Set<String> seen) async {
    seen.add(file.path);
    final cached = _transcripts[file.path];
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) {
        _transcripts.remove(file.path);
        return '';
      }
      final reader = await file.open();
      try {
        final (tail, partial) = await _readTail(reader, stat.size);
        if (cached != null && cached.$1 == stat.size && cached.$2 == tail) {
          return cached.$3;
        }
        final text = parseClaudeConclusion(tail, partial: partial);
        final conclusion =
            text.isEmpty && partial && cached != null && stat.size > cached.$1
            ? cached.$3
            : text;
        _transcripts[file.path] = (stat.size, tail, conclusion);
        return conclusion;
      } finally {
        await reader.close();
      }
    } on FileSystemException {
      return cached?.$3 ?? '';
    }
  }

  @override
  String get id => 'claude';
  @override
  Duration get interval => const Duration(seconds: 2);

  @override
  Future<SourcePoll> poll() async {
    final dir = Directory.fromUri(home.uri.resolve('.claude/sessions/'));
    if (!await dir.exists()) {
      _transcripts.clear();
      return const SourcePoll.unavailable(SourceIssue.missing);
    }
    final sessions = <AgentSession>[];
    final seen = <String>{};
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      try {
        final session = parseClaude(
          jsonDecode(await file.readAsString()),
          processStart,
        );
        if (session != null) {
          final transcript = _transcript(session);
          sessions.add(
            session.withState(
              session.state,
              conclusion: transcript == null
                  ? ''
                  : await _conclusion(transcript, seen),
              transcriptPath: transcript?.path,
              lastActivity: await file.lastModified(),
            ),
          );
        }
      } on FileSystemException {
        // A clean exit can remove the file while it is being read.
      } on FormatException {
        // A file mid-write is retried on the next poll.
      }
    }
    _transcripts.removeWhere((path, _) => !seen.contains(path));
    return SourcePoll(sessions);
  }
}

class PiSource implements AgentSource {
  PiSource(this.home);
  final Directory home;
  final _files = <String, (int, String, String, AgentSession)>{};
  @override
  String get id => 'pi';
  @override
  Duration get interval => const Duration(seconds: 5);

  @override
  Future<SourcePoll> poll() async {
    final dir = Directory.fromUri(home.uri.resolve('.pi/agent/sessions/'));
    if (!await dir.exists()) {
      _files.clear();
      return const SourcePoll.unavailable(SourceIssue.missing);
    }
    final now = DateTime.now();
    final sessions = <AgentSession>[];
    final seen = <String>{};
    await for (final file in dir.list(recursive: true, followLinks: false)) {
      if (file is! File || !file.path.endsWith('.jsonl')) continue;
      try {
        final stat = await file.stat();
        final age = now.difference(stat.modified);
        if (age > const Duration(hours: 12)) continue;
        final path = file.path;
        final cached = _files[path];
        final AgentSession session;
        final reader = await file.open();
        try {
          final (tail, partial) = await _readTail(reader, stat.size);
          var head = tail;
          if (partial) {
            await reader.setPosition(0);
            head = utf8.decode(await reader.read(4096), allowMalformed: true);
          }
          final newline = head.indexOf('\n');
          if (newline == -1) continue;
          final header = head.substring(0, newline);
          if (cached != null &&
              cached.$1 == stat.size &&
              cached.$2 == header &&
              cached.$3 == tail) {
            session = cached.$4;
          } else {
            final previous =
                partial &&
                    cached != null &&
                    cached.$2 == header &&
                    stat.size >= cached.$1
                ? cached.$4
                : null;
            final parsed = parsePi(
              jsonDecode(header),
              tail,
              Duration.zero,
              partial: partial,
              previousTitle: previous?.title ?? '',
              previousConclusion: previous?.conclusion ?? '',
            );
            if (parsed == null) continue;
            session = parsed;
            _files[path] = (stat.size, header, tail, session);
          }
        } finally {
          await reader.close();
        }
        seen.add(path);
        final aged = piAtAge(session, age);
        sessions.add(
          aged.withState(
            aged.state,
            transcriptPath: path,
            lastActivity: stat.modified,
          ),
        );
      } on FileSystemException {
        // The file may have been moved or removed since the listing.
      } on FormatException {
        // The header may not yet be committed.
      }
    }
    _files.removeWhere((path, _) => !seen.contains(path));
    return SourcePoll(sessions);
  }
}

class OrcaSource implements AgentSource {
  @override
  String get id => 'orca';
  @override
  Duration get interval => const Duration(seconds: 5);

  @override
  Future<SourcePoll> poll() async {
    // On Linux bare “orca” can be the GNOME screen reader.
    var executable = Platform.isWindows ? 'orca.exe' : 'orca-ide';
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (Platform.isWindows && localAppData != null) {
      final installed = File(
        '$localAppData/Programs/orca/resources/bin/orca.exe',
      );
      if (await installed.exists()) executable = installed.path;
    }
    try {
      final environment = Map.of(Platform.environment)
        ..remove('ORCA_PAIRING_CODE')
        ..remove('ORCA_ENVIRONMENT');
      final process = await Process.start(
        executable,
        [
          'worktree',
          'ps',
          '--limit',
          '1000',
          '--environment',
          'local',
          '--json',
        ],
        environment: environment,
        includeParentEnvironment: false,
      );
      final (code, output, _) =
          await (
            process.exitCode,
            process.stdout
                .transform(const Utf8Decoder(allowMalformed: true))
                .join(),
            process.stderr.drain<void>(),
          ).wait.timeout(
            const Duration(seconds: 4),
            onTimeout: () {
              process.kill();
              throw TimeoutException('Orca did not respond');
            },
          );
      if (code != 0) return const SourcePoll.unavailable(SourceIssue.offline);
      final children = <AgentSession>[];
      final sessions = parseOrca(jsonDecode(output), children: children);
      return SourcePoll(sessions, children: children);
    } on ProcessException catch (e) {
      return SourcePoll.unavailable(
        e.errorCode == 2 ? SourceIssue.missing : SourceIssue.unreadable,
      );
    } on TimeoutException {
      return const SourcePoll.unavailable(SourceIssue.offline);
    } on FormatException {
      return const SourcePoll.unavailable(SourceIssue.unreadable);
    }
  }
}

class HerdrSource implements AgentSource {
  @override
  String get id => 'herdr';
  @override
  Duration get interval => const Duration(seconds: 5);

  @override
  Future<SourcePoll> poll() async {
    try {
      final result = await Process.run('herdr', ['agent', 'list']);
      if (result.exitCode == 0) {
        return SourcePoll(parseHerdr(jsonDecode(result.stdout as String)));
      }
      final message = '${result.stderr}\n${result.stdout}'.toLowerCase();
      return SourcePoll.unavailable(
        message.contains('elevated server')
            ? SourceIssue.elevated
            : SourceIssue.offline,
      );
    } on ProcessException catch (e) {
      return SourcePoll.unavailable(
        e.errorCode == 2 ? SourceIssue.missing : SourceIssue.unreadable,
      );
    } on FormatException {
      return const SourcePoll.unavailable(SourceIssue.unreadable);
    }
  }
}
