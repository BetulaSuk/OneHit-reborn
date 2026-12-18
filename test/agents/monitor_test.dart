import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/plugins/agents/agent_session.dart';
import 'package:onehit/plugins/agents/monitor.dart';

class _Source implements AgentSource {
  _Source(this.id);
  @override
  final String id;
  @override
  Duration get interval => const Duration(seconds: 2);
  List<AgentSession> sessions = [];
  int polls = 0;
  Completer<SourcePoll>? pending;
  @override
  Future<SourcePoll> poll() async {
    polls++;
    return pending == null ? SourcePoll(sessions) : pending!.future;
  }
}

AgentSession session(
  String source,
  AgentState state, {
  String? title,
  AgentRef? ref,
  String? agent,
  String? id,
  String cwd = r'C:\work\Demo',
  String? transcriptPath,
  DateTime? lastActivity,
  String conclusion = '',
  String detail = '',
}) => AgentSession(
  source: source,
  id: id ?? source,
  agent: agent ?? source,
  state: state,
  title: title ?? '',
  cwd: cwd,
  transcriptPath: transcriptPath,
  lastActivity: lastActivity,
  ref: ref,
  conclusion: conclusion,
  detail: detail,
);

void main() {
  testWidgets(
    'first idle is quiet; seen work latches done until work or disappearance',
    (tester) async {
      final source = _Source('pi')..sessions = [session('pi', AgentState.idle)];
      final monitor = AgentMonitor([source], onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure({'pi'});
      await tester.pump();
      expect(monitor.notices((_) => true), isEmpty);
      source.sessions = [session('pi', AgentState.working)];
      await tester.pump(const Duration(seconds: 2));
      expect(monitor.notices((_) => true), isEmpty);
      source.sessions = [session('pi', AgentState.idle)];
      await tester.pump(const Duration(seconds: 2));
      expect(monitor.notices((_) => true).single.text, contains('Demo'));
      await tester.pump(const Duration(seconds: 2));
      expect(monitor.notices((_) => true).single.key, 'pi:pi');
      source.sessions = [session('pi', AgentState.working)];
      await tester.pump(const Duration(seconds: 2));
      expect(monitor.notices((_) => true), isEmpty);
      source.sessions = [];
      await tester.pump(const Duration(seconds: 2));
      source.sessions = [session('pi', AgentState.idle)];
      await tester.pump(const Duration(seconds: 2));
      expect(monitor.notices((_) => true), isEmpty);
      monitor.dispose();
    },
  );

  testWidgets(
    'first poll raises direct done, waiting, stopped and error; switches filter',
    (tester) async {
      final sources = [
        _Source('t3')..sessions = [session('t3', AgentState.done)],
        _Source('herdr')..sessions = [session('herdr', AgentState.done)],
        _Source('claude')..sessions = [session('claude', AgentState.waiting)],
        _Source('pi')
          ..sessions = [
            session('pi', AgentState.error),
            const AgentSession(
              source: 'pi',
              id: 'other',
              agent: 'pi',
              state: AgentState.stopped,
            ),
          ],
      ];
      final monitor = AgentMonitor(sources, onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure(sources.map((s) => s.id).toSet());
      await tester.pump();
      expect(monitor.notices((_) => true), hasLength(5));
      expect(
        monitor.notices((state) => state == AgentState.done).map((n) => n.key),
        ['t3:t3', 'herdr:herdr'],
      );
      expect(
        monitor.notices((state) => state == AgentState.waiting).single.key,
        'claude:claude',
      );
      monitor.dispose();
    },
  );

  testWidgets(
    'T3 alone controls notifications for matched native sessions and panes',
    (tester) async {
      const ref = AgentRef('claude', 'id', 'abc');
      final claude = _Source('claude')
        ..sessions = [
          session(
            'claude',
            AgentState.waiting,
            title: 'Project',
            ref: ref,
            conclusion: 'The draft is ready.',
            detail: 'Approve the preview',
          ),
        ];
      final herdr = _Source('herdr')
        ..sessions = [session('herdr', AgentState.error, ref: ref)];
      final pi = _Source('pi')
        ..sessions = [session('pi', AgentState.stopped, title: 'Project')];
      final t3 = _Source('t3')
        ..sessions = [session('t3', AgentState.working, title: 'Project')];
      final monitor = AgentMonitor([claude, herdr, pi, t3], onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure({'claude', 'herdr'});
      await tester.pump();
      expect(
        monitor.notices((state) => state == AgentState.waiting).single.key,
        'claude:claude',
      );
      monitor.configure({'claude', 'herdr', 'pi', 't3'});
      await tester.pump();
      expect(monitor.notices((_) => true), isEmpty);
      t3.sessions = [
        session(
          't3',
          AgentState.done,
          title: 'Project',
          conclusion: 'Main reply',
        ),
      ];
      await tester.pump(const Duration(seconds: 2));
      final merged = monitor.notices((_) => true).single;
      expect(merged.key, 't3:t3');
      expect(merged.icon, 'agents.t3');
      expect(merged.body, 'Main reply');
      expect(monitor.notices((s) => s == AgentState.waiting), isEmpty);
      monitor.dispose();
    },
  );

  testWidgets(
    'Orca hides native copies and descendants without a startup flash',
    (tester) async {
      final pi = _Source('pi')
        ..sessions = [
          session(
            'pi',
            AgentState.stopped,
            transcriptPath: 'C:/logs/main.jsonl',
          ),
          const AgentSession(
            source: 'pi',
            id: 'child',
            agent: 'pi',
            state: AgentState.error,
            parentPath: 'C:/logs/main.jsonl',
          ),
          session('pi', AgentState.error, id: 'independent', cwd: 'C:/other'),
        ];
      final orca = _Source('orca')..pending = Completer<SourcePoll>();
      final monitor = AgentMonitor([pi, orca], onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure({'pi', 'orca'});
      await tester.pump();
      expect(monitor.notices((_) => true), isEmpty);
      orca.pending!.complete(
        SourcePoll([
          session(
            'orca',
            AgentState.waiting,
            agent: 'pi',
            cwd: 'c:/WORK/Demo',
            title: 'Main',
          ),
        ]),
      );
      await tester.pump();
      expect(
        monitor.notices((_) => true).map((n) => n.key),
        unorderedEquals(['orca:orca', 'pi:independent']),
      );
      monitor.dispose();
    },
  );

  testWidgets(
    'T3 child titles suppress native reminders, not the main thread',
    (tester) async {
      final pi = _Source('pi')
        ..sessions = [session('pi', AgentState.error, title: 'Build worker')];
      final t3 = _Source('t3')..pending = Completer<SourcePoll>();
      t3.pending!.complete(
        SourcePoll(
          [session('t3', AgentState.working, title: 'Main')],
          children: [
            session(
              't3',
              AgentState.unknown,
              id: 'child',
              title: 'Build worker',
            ),
          ],
        ),
      );
      final monitor = AgentMonitor([pi, t3], onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure({'pi', 't3'});
      await tester.pump();
      expect(monitor.notices((_) => true), isEmpty);
      monitor.dispose();
    },
  );

  for (final (name, ref, candidates, merged)
      in <(String, AgentRef?, int, bool)>[
        (
          'absolute path with case and separator differences',
          const AgentRef('pi', 'path', r'C:/WORK/Demo/logs/./turn.jsonl'),
          1,
          true,
        ),
        (
          'path relative to pane cwd',
          const AgentRef('pi', 'path', r'.\logs\turn.jsonl'),
          1,
          true,
        ),
        ('session ID', const AgentRef('pi', 'id', 'native'), 1, true),
        ('cwd fallback', null, 1, true),
        ('ambiguous cwd fallback', null, 2, false),
        ('stale cwd candidate', null, 0, false),
      ]) {
    testWidgets('herdr pi matching: $name', (tester) async {
      final pi = _Source('pi')
        ..sessions = [
          session(
            'pi',
            AgentState.done,
            id: 'native',
            title: 'Own title',
            transcriptPath: r'C:\work\Demo\logs\turn.jsonl',
            lastActivity: DateTime.now().subtract(
              Duration(minutes: candidates == 0 ? 6 : 1),
            ),
            conclusion: 'Own reply',
          ),
          if (candidates == 2)
            session(
              'pi',
              AgentState.done,
              id: 'other',
              lastActivity: DateTime.now(),
            ),
        ];
      final herdr = _Source('herdr')
        ..sessions = [
          session(
            'herdr',
            AgentState.waiting,
            agent: 'pi',
            ref: ref,
            cwd: r'c:/WORK/demo/',
          ),
        ];
      final monitor = AgentMonitor([herdr, pi], onChange: () {});
      addTearDown(monitor.dispose);
      monitor.configure({'herdr', 'pi'});
      await tester.pump();
      final notices = monitor.notices((_) => true);
      if (merged) {
        expect(notices.single.key, 'pi:native');
        expect(notices.single.icon, 'agents.pi');
        expect(notices.single.text, contains('Own title'));
        expect(notices.single.body, 'Own reply');
        expect(
          monitor.notices((state) => state == AgentState.waiting).single.key,
          'pi:native',
        );
      } else {
        expect(
          notices.map((n) => n.key),
          containsAll(['herdr:herdr', 'pi:native']),
        );
      }
      monitor.dispose();
    });
  }

  testWidgets('notices expand and choose the logo by agent, not state', (
    tester,
  ) async {
    final sources = [
      _Source('claude')..sessions = [session('claude', AgentState.waiting)],
      _Source('pi')..sessions = [session('pi', AgentState.stopped)],
      _Source('herdr')
        ..sessions = [
          session('herdr', AgentState.done, agent: 'Claude Code', id: 'c'),
          session('herdr', AgentState.waiting, agent: 'Codex', id: 'x'),
          session('herdr', AgentState.error, agent: 'Gemini', id: 'g'),
        ],
      _Source('t3')
        ..sessions = [session('t3', AgentState.done, agent: 'codex')],
    ];
    final monitor = AgentMonitor(sources, onChange: () {});
    monitor.configure(sources.map((s) => s.id).toSet());
    await tester.pump();
    final notices = monitor.notices((_) => true);
    expect(
      {for (final notice in notices) notice.key: notice.icon},
      {
        'claude:claude': 'agents.claude',
        'pi:pi': 'agents.pi',
        'herdr:c': 'agents.claude',
        'herdr:x': 'agents.codex',
        'herdr:g': 'agents.herdr',
        't3:t3': 'agents.t3',
      },
    );
    expect(notices.every((n) => n.expand), isTrue);
    monitor.dispose();
  });

  testWidgets(
    'a new conclusion changes only the body, even with a long title',
    (tester) async {
      final title = List.filled(12, 'Sample').join(' ');
      final source = _Source('pi');
      AgentSession stopped(String conclusion) => session(
        'pi',
        AgentState.stopped,
        title: title,
        conclusion: conclusion,
      );
      source.sessions = [stopped('One.')];
      final monitor = AgentMonitor([source], onChange: () {});
      monitor.configure({'pi'});
      await tester.pump();
      final first = monitor.notices((_) => true).single;
      expect(first.body, '$title · One.');
      expect(first.text, isNot(contains(title)));
      source.sessions = [stopped('Two.')];
      await tester.pump(const Duration(seconds: 2));
      final next = monitor.notices((_) => true).single;
      expect(next.body, '$title · Two.');
      expect(next.text, first.text);
      expect(next.sig, first.sig);
      monitor.dispose();
    },
  );

  testWidgets('a slow poll never overlaps itself or publishes after disable', (
    tester,
  ) async {
    final source = _Source('pi')..pending = Completer();
    final monitor = AgentMonitor([source], onChange: () {});
    addTearDown(monitor.dispose);
    monitor.configure({'pi'});
    await tester.pump(const Duration(seconds: 6));
    expect(source.polls, 1);
    monitor.configure({});
    source.pending!.complete(SourcePoll([session('pi', AgentState.error)]));
    await tester.pump();
    expect(monitor.notices((_) => true), isEmpty);
    expect(monitor.results, isEmpty);
  });

  testWidgets('a stall keeps one signature while its minutes count up', (
    tester,
  ) async {
    AgentSession stalled(int minutes) => AgentSession(
      source: 'pi',
      id: 'pi',
      agent: 'pi',
      state: AgentState.stopped,
      cwd: r'C:\work\Demo',
      inactiveMinutes: minutes,
    );
    final source = _Source('pi')..sessions = [stalled(6)];
    final monitor = AgentMonitor([source], onChange: () {});
    addTearDown(monitor.dispose);
    monitor.configure({'pi'});
    await tester.pump();
    final first = monitor.notices((_) => true).single;
    source.sessions = [stalled(7)];
    await tester.pump(const Duration(seconds: 2));
    final next = monitor.notices((_) => true).single;
    expect(next.text, isNot(first.text));
    expect(next.sig, first.sig);
    monitor.dispose();
  });
}
