import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/plugins/agents/agent_session.dart';
import 'package:onehit/plugins/agents/local_sources.dart';

void main() {
  late Directory home;
  setUp(
    () async => home = await Directory.systemTemp.createTemp('onehit_agents'),
  );
  tearDown(() async => home.delete(recursive: true));

  Future<File> write(String path, String contents) async {
    final file = File.fromUri(home.uri.resolve(path));
    await file.parent.create(recursive: true);
    return file.writeAsString(contents);
  }

  String message(String type, String content) => jsonEncode({
    'type': type,
    'message': {
      'role': 'assistant',
      'stopReason': 'toolUse',
      'content': [
        {'type': 'text', 'text': content},
      ],
    },
  });

  test('Claude resolves the transcript by cwd and id and caches its tail', () async {
    final source = ClaudeSource(home, processStart: (_) => '1');
    final metadata = jsonEncode({
      'pid': 42,
      'procStart': '1',
      'sessionId': 'invented-id',
      'cwd': r'C:\work\Sample.foo',
      'name': 'Sample title',
      'status': 'waiting',
      'waitingFor': 'Approval',
    });
    final sessionFile = await write('.claude/sessions/42.json', metadata);
    final transcript = await write(
      '.claude/projects/C--work-Sample-foo/invented-id.jsonl',
      '${message('assistant', 'Outside the tail')}\n${' ' * 65536}\n',
    );
    expect((await source.poll()).sessions.single.conclusion, isEmpty);

    final line = message('assistant', 'Check the draft');
    await transcript.writeAsString('$line\n', mode: FileMode.append);
    final session = (await source.poll()).sessions.single;
    expect(session.title, 'Sample title');
    expect(session.conclusion, 'Check the draft');
    expect(session.detail, 'Approval');

    final mtime = await transcript.lastModified();
    final revised = message('assistant', 'Check the plans');
    expect(revised.length, line.length);
    // A same-length rewrite can leave the reported modification time unchanged.
    await transcript.writeAsString(
      '${message('assistant', 'Outside the tail')}\n${' ' * 65536}\n$revised\n',
    );
    await transcript.setLastModified(mtime);
    expect((await source.poll()).sessions.single.conclusion, 'Check the plans');
    await transcript.setLastModified(mtime.add(const Duration(seconds: 2)));
    expect((await source.poll()).sessions.single.conclusion, 'Check the plans');

    await sessionFile.delete();
    expect((await source.poll()).sessions, isEmpty);
  });

  test('pi sees a same-length reply rewrite with unchanged mtime', () async {
    const path = '.pi/agent/sessions/sample/invented.jsonl';
    const header = '{"type":"session","id":"invented","cwd":"/sample"}\n';
    final source = PiSource(home);
    final file = await write(path, '$header${message('message', 'First')}\n');
    expect((await source.poll()).sessions.single.conclusion, 'First');
    final mtime = await file.lastModified();
    await file.writeAsString('$header${message('message', 'Other')}\n');
    await file.setLastModified(mtime);
    expect((await source.poll()).sessions.single.conclusion, 'Other');
  });

  test(
    'pi keeps the cached title and conclusion as an unchanged tool call ages',
    () async {
      final header = await write(
        '.pi/agent/sessions/sample/invented.jsonl',
        '{"type":"session","id":"invented","cwd":"/sample"}\n'
            '{"type":"session_info","name":"Sample title"}\n'
            '${message('message', 'Check the draft')}\n',
      );
      await header.setLastModified(
        DateTime.now().subtract(const Duration(minutes: 6)),
      );
      final source = PiSource(home);
      for (var i = 0; i < 2; i++) {
        final session = (await source.poll()).sessions.single;
        expect(session.title, 'Sample title');
        expect(session.conclusion, 'Check the draft');
        expect(session.state, AgentState.stopped);
        expect(session.inactiveMinutes, 6);
      }
    },
  );
}
