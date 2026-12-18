import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/plugins/agents/agent_session.dart';
import 'package:onehit/plugins/agents/parsers.dart';

String fixture(String name) =>
    File('test/agents/fixtures/$name').readAsStringSync();

void main() {
  test('Orca lists sessions with stable IDs, state and plain-text replies', () {
    final sessions = parseOrca(
      jsonDecode(r'''{
      "ok": true,
      "result": {"worktrees": [{"path":"C:/Demo","displayName":"Demo","agents": [
        {"orcaSessionId":"chat-1","agentType":"pi","state":"waiting",
         "mainAgent":{"state":"done","outcome":"success"},
         "conversationName":"Build check","lastAssistantMessage":"**Checks passed.**",
         "children":[{"orcaSessionId":"nested","state":"waiting"}]},
        {"orcaSessionId":"nested","state":"done"},
        {"orcaSessionId":"child","parentPaneKey":"parent","state":"error"},
        {"orcaSessionId":"terminal-1","agentType":"codex","state":"working"},
        {"orcaSessionId":"terminal-2","state":"waiting"},
        {"orcaSessionId":"terminal-3","state":"unrecognized"},
        {"state":"done"}
      ]}]}
    }'''),
    );
    expect(sessions.map((s) => s.key), [
      'orca:chat-1',
      'orca:terminal-1',
      'orca:terminal-2',
      'orca:terminal-3',
    ]);
    expect(sessions.map((s) => s.state), [
      AgentState.done,
      AgentState.working,
      AgentState.waiting,
      AgentState.unknown,
    ]);
    expect(sessions.first.cwd, 'C:/Demo');
    expect(sessions.first.title, 'Build check');
    expect(sessions.first.conclusion, 'Checks passed.');
    expect(sessions[1].title, 'Demo');
    expect(sessions[1].conclusion, isEmpty);
  });

  test('Orca distinguishes an empty agent list from an invalid reply', () {
    expect(
      parseOrca({
        'ok': true,
        'result': {'worktrees': []},
      }),
      isEmpty,
    );
    expect(() => parseOrca({'ok': false}), throwsFormatException);
  });

  final claude = jsonDecode(fixture('claude.json')) as List;
  final claudeStates = [
    AgentState.working,
    AgentState.idle,
    AgentState.waiting,
    AgentState.stopped,
    AgentState.stopped,
  ];
  for (var i = 0; i < claudeStates.length; i++) {
    test('Claude fixture $i: ${claudeStates[i].name}', () {
      final session = parseClaude(
        claude[i],
        (pid) => switch (pid) {
          4 => null,
          5 => '134000000000000001',
          _ => '134000000000000000',
        },
      )!;
      expect(session.state, claudeStates[i]);
      expect(session.title, 'Demo');
      expect(session.ref, AgentRef('claude', 'id', 'cc-$i'));
      if (i == 2) expect(session.detail, 'approval');
    });
  }

  test('Claude uses the last visible text block despite a later tool call', () {
    expect(
      parseClaudeConclusion(fixture('claude-transcript.jsonl')),
      'Ready to check the sample',
    );
  });

  test('a long conclusion is cut at a word with an ellipsis', () {
    final text = List.filled(80, 'Example').join(' ');
    final excerpt = parseClaudeConclusion(
      jsonEncode({
        'type': 'assistant',
        'message': {
          'role': 'assistant',
          'content': [
            {'type': 'text', 'text': text},
          ],
        },
      }),
    );
    expect(excerpt, '${List.filled(50, 'Example').join(' ')}…');
    expect(excerpt.length, 400);
  });

  final lines = const LineSplitter().convert(fixture('pi.jsonl'));
  final header = jsonDecode(lines.first);
  final piStates = [
    AgentState.working,
    AgentState.working,
    AgentState.working,
    AgentState.idle,
    AgentState.stopped,
    AgentState.error,
  ];
  for (var i = 0; i < piStates.length; i++) {
    test('pi fixture $i: ${piStates[i].name}', () {
      final session = parsePi(
        header,
        'partial\n${lines[1]}\n${lines[i + 2]}\n',
        const Duration(minutes: 4),
        partial: true,
      )!;
      expect(session.title, 'Demo');
      expect(session.state, piStates[i]);
      if (i == 5) expect(session.detail, 'provider error');
    });
  }
  test('pi keeps assistant text when tool activity is newer', () {
    final session = parsePi(header, '''${lines[1]}
{"type":"message","message":{"role":"assistant","stopReason":"stop","content":[{"type":"text","text":"**Saved** the `draft`."}]}}
{"type":"message","message":{"role":"assistant","stopReason":"toolUse","content":[{"type":"toolCall","name":"fake-tool"}]}}
''', Duration.zero)!;
    expect(session.title, 'Demo');
    expect(session.conclusion, 'Saved the draft.');
    expect(session.state, AgentState.working);
  });
  test('pi stale work stops exactly at five minutes', () {
    for (final line in lines.sublist(2, 5)) {
      final session = parsePi(header, line, const Duration(minutes: 5))!;
      expect(session.state, AgentState.stopped);
      expect(session.inactiveMinutes, 5);
    }
  });
  test('pi forgets files older than twelve hours', () {
    expect(
      parsePi(header, lines[2], const Duration(hours: 12, seconds: 1)),
      isNull,
    );
  });
  test(
    'pi ignores a torn final line and preserves head title outside tail',
    () {
      final session = parsePi(
        header,
        '${lines[5]}\n{"type":',
        Duration.zero,
        previousTitle: 'Earlier',
      )!;
      expect(session.state, AgentState.idle);
      expect(session.title, 'Earlier');
    },
  );

  test('herdr maps every status, retaining its native ref', () {
    final sessions = parseHerdr(jsonDecode(fixture('herdr.json')));
    expect(sessions.map((s) => s.state), [
      AgentState.idle,
      AgentState.working,
      AgentState.waiting,
      AgentState.done,
      AgentState.unknown,
    ]);
    expect(sessions.first.ref, const AgentRef('codex', 'id', 'cx-0'));
    expect(sessions.first.title, 'sample-codex');
    expect(sessions.first.conclusion, isEmpty);
  });

  test(
    'T3 conclusion picks the latest nonempty assistant message by position',
    () {
      expect(
        parseT3Conclusion([
          {
            'type': 'assistant_message',
            'position': 10,
            'text': '**Checked** the [draft](https://example.test).',
          },
          {'type': 'assistant_message', 'position': 5, 'text': 'Earlier'},
          {'type': 'user_message', 'position': 11, 'text': 'Prompt'},
          {'type': 'reasoning', 'position': 12, 'text': 'Thinking'},
          {'type': 'assistant_message', 'position': 13, 'text': ''},
        ]),
        'Checked the draft.',
      );
    },
  );

  final t3 = jsonDecode(fixture('t3.json')) as List;
  final t3States = [
    ...List.filled(5, AgentState.working),
    AgentState.waiting,
    AgentState.done,
    AgentState.idle,
    AgentState.stopped,
    AgentState.stopped,
    AgentState.error,
    AgentState.idle,
    AgentState.idle,
    AgentState.idle,
    AgentState.waiting,
    null,
    null,
    null,
  ];
  for (var i = 0; i < t3States.length; i++) {
    test('T3 fixture $i: ${t3States[i]?.name ?? 'skipped'}', () {
      final session = parseT3(t3[i], pending: i == 5);
      expect(session?.state, t3States[i]);
      if (session != null) expect(session.title, 'Demo $i');
    });
  }
}
