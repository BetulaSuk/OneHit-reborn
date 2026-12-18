import 'dart:async';
import 'dart:io';

import '../../plugin.dart';
import 'agent_session.dart';
import 'agent_strings.dart';
import 'parsers.dart';

abstract interface class AgentSource {
  String get id;
  Duration get interval;
  Future<SourcePoll> poll();
}

class SourcePoll {
  const SourcePoll(this.sessions, {this.issue, this.children = const []});
  const SourcePoll.unavailable(SourceIssue reason)
    : this(const [], issue: reason);
  final List<AgentSession> sessions;
  final List<AgentSession> children;
  final SourceIssue? issue;
}

class AgentMonitor {
  AgentMonitor(this._sources, {required this.onChange});

  final List<AgentSource> _sources;
  final void Function() onChange;
  final _results = <String, SourcePoll>{};
  final _due = <String, int>{};
  final _runs = <String, Object>{};
  final _busy = <String>{};
  final _worked = <String>{};
  final _done = <String>{};
  final _conditions = <String, (AgentState, int)>{};
  int _revision = 0;
  List<AgentSession> _current = [];
  Timer? _timer;
  int _elapsedMs = 0;

  Map<String, SourcePoll> get results => Map.unmodifiable(_results);

  void configure(Set<String> enabled) {
    final before = _runs.length;
    _runs.removeWhere((id, _) => !enabled.contains(id));
    final changed = before != _runs.length;
    _results.removeWhere((id, _) => !enabled.contains(id));
    for (final source in _sources) {
      if (!enabled.contains(source.id) || _runs.containsKey(source.id)) {
        continue;
      }
      _runs[source.id] = Object();
      _due[source.id] = _elapsedMs;
    }
    if (_runs.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (timer) {
        _elapsedMs += 1000;
        _pollDue();
      });
    }
    if (changed) _update();
    _pollDue();
  }

  void _pollDue() {
    for (final source in _sources) {
      final run = _runs[source.id];
      if (run == null ||
          _busy.contains(source.id) ||
          _due[source.id]! > _elapsedMs) {
        continue;
      }
      _due[source.id] = _elapsedMs + source.interval.inMilliseconds;
      _busy.add(source.id);
      unawaited(_poll(source, run));
    }
  }

  Future<void> _poll(AgentSource source, Object run) async {
    SourcePoll result;
    try {
      result = await source.poll();
    } on Exception {
      result = const SourcePoll.unavailable(SourceIssue.unreadable);
    } finally {
      _busy.remove(source.id);
    }
    if (_runs[source.id] != run) {
      _pollDue();
      return;
    }
    _results[source.id] = result;
    _update();
  }

  static const _urgency = [
    AgentState.unknown,
    AgentState.idle,
    AgentState.working,
    AgentState.done,
    AgentState.stopped,
    AgentState.error,
    AgentState.waiting,
  ];

  static String _agentKind(String agent) => switch (agent.toLowerCase()) {
    'claude-code' || 'claude code' => 'claude',
    final kind => kind,
  };

  static String? _path(String value, {String cwd = ''}) {
    if (value.isEmpty) return null;
    final windows =
        Platform.isWindows ||
        RegExp(r'^[a-z]:|^\\\\', caseSensitive: false).hasMatch(value) ||
        RegExp(r'^[a-z]:|^\\\\', caseSensitive: false).hasMatch(cwd);
    try {
      var uri = Uri.file(value, windows: windows);
      if (!uri.hasScheme) {
        if (cwd.isEmpty) return null;
        final base = Uri.directory(cwd, windows: windows);
        if (!base.hasScheme) return null;
        uri = base.resolveUri(uri);
      }
      final normalized = uri.normalizePath().toFilePath(windows: windows);
      final path = normalized.replaceAll(RegExp(r'[/\\]+$'), '');
      return windows ? path.toLowerCase() : path;
    } on ArgumentError {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  static AgentSession? _nativeFor(
    AgentSession pane,
    List<AgentSession> natives,
    DateTime now,
  ) {
    final ref = pane.ref;
    final kind = _agentKind(
      ref?.agent ?? (pane.agentKind.isNotEmpty ? pane.agentKind : pane.agent),
    );
    final path = ref?.kind == 'path' ? _path(ref!.value, cwd: pane.cwd) : null;
    final cwd = _path(pane.cwd);
    return natives.where((session) {
      if (session.source != kind) return false;
      if (ref?.kind == 'id') {
        final identity = AgentRef(kind, 'id', ref!.value);
        return identity == session.ref ||
            identity == AgentRef(kind, 'id', session.id);
      }
      if (path != null) return path == _path(session.transcriptPath ?? '');
      final activity = session.lastActivity;
      return cwd != null &&
          cwd == _path(session.cwd) &&
          activity != null &&
          now.difference(activity) <= const Duration(minutes: 5);
    }).singleOrNull;
  }

  void _update() {
    final sessions = [for (final s in _sources) ...?_results[s.id]?.sessions];
    final hosts = [
      for (final id in ['orca', 't3']) ...?_results[id]?.sessions,
      for (final id in ['orca', 't3']) ...?_results[id]?.children,
    ];
    final natives = sessions
        .where((s) => s.source == 'claude' || s.source == 'pi')
        .toList();
    final now = DateTime.now();
    // Don't announce a native copy before its host's initial poll finishes.
    final pending = [
      'orca',
      't3',
    ].any((id) => _runs.containsKey(id) && !_results.containsKey(id));
    bool hosted(AgentSession local) {
      final kind = _agentKind(local.ref?.agent ?? local.agent);
      final cwd = _path(local.cwd);
      return hosts.any((host) {
        final sameKind = _agentKind(host.agent) == kind;
        if (sameKind &&
            host.id.isNotEmpty &&
            (host.id == local.id || host.id == local.ref?.value)) {
          return true;
        }
        final root = _path(host.cwd);
        if (root != null && cwd != null && root != cwd) return false;
        if (local.title.isNotEmpty && local.title == host.title) {
          return sameKind || host.source == 't3';
        }
        // Orca uses a different ID and often leaves pi's session unnamed.
        return local.source != 'herdr' &&
            sameKind &&
            root != null &&
            root == cwd &&
            local.title.isEmpty;
      });
    }

    final hidden = natives.where(hosted).toSet();
    final byPath = {for (final s in natives) ?_path(s.transcriptPath ?? ''): s};
    bool hiddenNative(AgentSession session) {
      final seen = <AgentSession>{};
      AgentSession? current = session;
      while (current != null && seen.add(current)) {
        if (hidden.contains(current)) return true;
        current = byPath[_path(current.parentPath)];
      }
      return false;
    }

    final groups = <Object, (AgentSession, AgentSession, String)>{};
    for (final session in sessions) {
      final native = session.source == 'herdr'
          ? _nativeFor(session, natives, now)
          : null;
      if (session.source != 'orca' && session.source != 't3') {
        if (pending ||
            hiddenNative(native ?? session) ||
            (session.source == 'herdr' && hosted(session))) {
          continue;
        }
      }
      final representative = native ?? session;
      final key = representative.ref ?? representative.key;
      final previous = groups[key];
      final canonical =
          native ??
          (previous == null ||
                  previous.$1.source == 'herdr' && session.source != 'herdr'
              ? session
              : previous.$1);
      final winner =
          previous == null ||
              _urgency.indexOf(session.state) >
                  _urgency.indexOf(previous.$2.state)
          ? session
          : previous.$2;
      final localConclusion =
          session.source != 't3' && session.conclusion.isNotEmpty
          ? session.conclusion
          : previous?.$3 ?? '';
      groups[key] = (canonical, winner, localConclusion);
    }
    final next = <AgentSession>[];
    for (final (canonical, winner, localConclusion) in groups.values) {
      final key = canonical.key;
      final state = winner.state;
      if (state == AgentState.working) _worked.add(key);
      if (state != AgentState.idle) _done.remove(key);
      if (state != AgentState.waiting &&
          state != AgentState.working &&
          _worked.remove(key) &&
          state == AgentState.idle) {
        _done.add(key);
      }
      final visibleState = state == AgentState.idle && _done.contains(key)
          ? AgentState.done
          : state;
      final previous = _conditions[key];
      if (previous?.$1 != visibleState) {
        _conditions[key] = (visibleState, previous == null ? 0 : ++_revision);
      }
      next.add(
        canonical.withState(
          visibleState,
          from: winner,
          conclusion: canonical.conclusion.isEmpty
              ? localConclusion
              : canonical.conclusion,
        ),
      );
    }
    final present = next.map((s) => s.key).toSet();
    _conditions.removeWhere((key, _) => !present.contains(key));
    _worked.removeWhere((key) => !present.contains(key));
    _done.removeWhere((key) => !present.contains(key));
    _current = next;
    onChange();
  }

  List<PluginNotice> notices(bool Function(AgentState) remind) => [
    for (final session in _current)
      if (remind(session.state) &&
          const {
            AgentState.waiting,
            AgentState.stopped,
            AgentState.error,
            AgentState.done,
          }.contains(session.state))
        _notice(session),
  ];

  PluginNotice _notice(AgentSession session) {
    final state = session.state;
    final label = switch (session.agent.toLowerCase()) {
      'claude' || 'claude-code' || 'claude code' => 'Claude Code',
      'pi' => 'pi',
      'codex' => 'Codex',
      'gemini' => 'Gemini',
      _ => session.agent.isEmpty ? sourceLabel(session.source) : session.agent,
    };
    final folder = session.cwd
        .split(RegExp(r'[/\\]'))
        .where((p) => p.isNotEmpty)
        .lastOrNull;
    final title = plainAgentText(session.title);
    final subject = shortenAgentText(
      title.isEmpty ? plainAgentText(folder ?? session.id) : title,
      64,
    );
    final minutes = session.inactiveMinutes;
    final detail = minutes == null
        ? plainAgentText(session.detail)
        : inactivePhrase(minutes);
    final headlineDetail = state == AgentState.waiting ? '' : detail;
    final waitingDetail = state == AgentState.waiting
        ? shortenAgentText(detail, 100)
        : '';
    final body = [
      if (title.isNotEmpty && title != subject) title,
      if (session.conclusion.isNotEmpty) session.conclusion,
    ].join(' · ');
    final suffix = waitingDetail.isEmpty
        ? ''
        : body.isEmpty
        ? waitingDetail
        : ' · $waitingDetail';
    final kind = session.agentKind.isEmpty ? session.agent : session.agentKind;
    final icon = switch (session.source) {
      'herdr' => switch (kind.toLowerCase()) {
        'claude' || 'claude-code' || 'claude code' => 'claude',
        'codex' => 'codex',
        _ => 'herdr',
      },
      _ => session.source,
    };
    final revision = _conditions[session.key]!.$2;
    final reason =
        session.condition ?? (minutes == null ? session.detail : 'inactive');
    return PluginNotice(
      key: session.key,
      // Distinguish a new episode even if a quiet state had no notice.
      sig: '${state.name}:$reason${revision == 0 ? '' : ':$revision'}',
      text:
          '${plainAgentText(label)} · $subject — ${statePhrase(state)}${headlineDetail.isEmpty ? '' : ' ($headlineDetail)'}',
      icon: 'agents.$icon',
      expand: true,
      body: body.isEmpty && suffix.isEmpty
          ? null
          : '${shortenAgentText(body, 400 - suffix.length)}$suffix',
      tone: switch (state) {
        AgentState.waiting => PluginTone.attention,
        AgentState.done => PluginTone.done,
        _ => PluginTone.stopped,
      },
    );
  }

  void dispose() {
    _timer?.cancel();
    _runs.clear();
  }
}
