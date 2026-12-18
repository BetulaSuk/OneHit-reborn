import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/plugins/agents/local_sources.dart';
import 'package:onehit/plugins/agents/t3_source.dart';

void main() {
  test(
    'poll live T3 with the existing read-only connection',
    () async {
      final source = T3Source(
        Directory(Platform.environment['USERPROFILE']!),
        () => Directory(
          '${Platform.environment['APPDATA']}/dev.onehit/onehit/plugins/agents',
        ),
        launchBrowser: (_) async => fail('Unexpected OAuth flow'),
      );
      final result = await source.poll();
      final counts = <String, int>{};
      for (final session in result.sessions) {
        counts.update(
          session.state.name,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      stdout.writeln('T3: ${result.sessions.length} threads; $counts');
      expect(result.issue, isNull);
      expect(result.sessions, isNotEmpty);
    },
    skip: !Platform.isWindows || Platform.environment['ONEHIT_LIVE_T3'] != '1',
  );
  test('poll the local Orca runtime', () async {
    final result = await OrcaSource().poll();
    expect(result.issue, isNull);
    stdout.writeln('Orca: ${result.sessions.length} sessions');
  }, skip: Platform.environment['ONEHIT_LIVE_ORCA'] != '1');

  test('read live agent sessions without credentials', () async {
    final home = Directory(Platform.environment['USERPROFILE']!);
    for (final source in [ClaudeSource(home), PiSource(home), HerdrSource()]) {
      final result = await source.poll();
      stdout.writeln(
        '${source.id}: ${result.issue?.name ?? 'connected'} · ${result.sessions.length}',
      );
    }
  }, skip: !Platform.isWindows || Platform.environment['ONEHIT_LIVE'] != '1');
}
