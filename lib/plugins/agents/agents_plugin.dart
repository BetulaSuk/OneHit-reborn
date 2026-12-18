import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../plugin.dart';
import 'agent_session.dart';
import 'agent_strings.dart';
import 'local_sources.dart';
import 'monitor.dart';
import 't3_oauth.dart';
import 't3_source.dart';

class AgentsPlugin extends OneHitPlugin {
  static const _sources = ['claude', 'pi', 'herdr', 'orca', 't3'];
  static const _optIn = {'orca', 't3'};
  static const _states = [
    AgentState.waiting,
    AgentState.stopped,
    AgentState.error,
    AgentState.done,
  ];
  final _notes = {for (final id in _sources) id: ValueNotifier<String?>(null)};
  AgentMonitor? _monitor;
  T3Source? _t3;
  bool _watchT3 = false;

  @override
  String get id => 'agents';
  @override
  String get name => agentsName;
  @override
  String get description => agentsDescription;

  @override
  final icons = const {
    'agents.claude': Icons.auto_awesome_rounded,
    'agents.pi': Icons.terminal_rounded,
    'agents.herdr': Icons.view_sidebar_rounded,
    'agents.orca': Icons.view_quilt_rounded,
    'agents.t3': Icons.forum_rounded,
    'agents.codex': Icons.code_rounded,
  };

  @override
  final images = const <String, ImageProvider>{
    'agents.claude': AssetImage('assets/agents/claude.png'),
    'agents.pi': AssetImage('assets/agents/pi.png'),
    'agents.herdr': AssetImage('assets/agents/herdr.png'),
    'agents.t3': AssetImage('assets/agents/t3.png'),
    'agents.codex': AssetImage('assets/agents/codex.png'),
  };

  @override
  List<PluginSwitch> get switches => [
    for (final id in _sources)
      PluginSwitch(
        key: 'source.$id',
        label: () => sourceLabel(id),
        defaultValue: !_optIn.contains(id),
        note: _notes[id],
      ),
    for (final state in _states)
      PluginSwitch(
        key: 'remind.${state.name}',
        label: () => remindLabel(state),
      ),
  ];

  /// Called by the app when settings change; no contract callback is needed.
  void syncSettings({bool allowConnect = true}) {
    final host = _host;
    if (host == null) return;
    final settings = host.settings;
    final enabled = {
      for (final id in _sources)
        if (_switch(settings, 'source.$id', !_optIn.contains(id))) id,
    };
    final watchT3 = enabled.contains('t3');
    final t3 = _t3;
    if (t3 != null && watchT3 != _watchT3) {
      if (!watchT3) {
        unawaited(t3.disconnect());
      } else if (allowConnect) {
        t3.activate();
      }
    }
    _watchT3 = watchT3;
    _monitor?.configure(enabled);
    _publish(host);
  }

  static bool _switch(
    Map<String, Object?> settings,
    String key, [
    bool fallback = true,
  ]) => settings[key] is bool ? settings[key] as bool : fallback;

  @override
  void attach(PluginHost host) {
    final home = Directory(
      Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          '.',
    );
    final t3 = _t3 ??= T3Source(
      home,
      () => _host!.dataDir,
      launchBrowser: (url) {
        _notes['t3']!.value = t3ApprovalNote;
        return T3OAuth.openBrowser(url);
      },
    );
    // Reuse the scheduler across plugin toggles so an old poll cannot overlap
    // the same source after a quick off/on.
    _monitor ??= AgentMonitor([
      ClaudeSource(home),
      PiSource(home),
      HerdrSource(),
      OrcaSource(),
      t3,
    ], onChange: () => _publish(_host));
    _host = host;
    syncSettings(allowConnect: false);
  }

  PluginHost? _host;

  void _publish(PluginHost? host) {
    final monitor = _monitor;
    if (host == null || monitor == null) return;
    final results = monitor.results;
    for (final MapEntry(key: id, value: note) in _notes.entries) {
      final result = results[id];
      note.value = id == 't3' && _watchT3 && _t3?.connecting == true
          ? t3ApprovalNote
          : result == null
          ? null
          : sourceNote(result.issue, result.sessions.length);
    }
    final settings = host.settings;
    host.show(
      monitor.notices((state) => _switch(settings, 'remind.${state.name}')),
    );
  }

  @override
  void detach() {
    _host = null;
    _watchT3 = false;
    final t3 = _t3;
    if (t3 != null) unawaited(t3.pause());
    _monitor?.configure({});
    for (final note in _notes.values) {
      note.value = null;
    }
  }
}
