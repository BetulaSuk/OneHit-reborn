import 'dart:convert';

import 'agent_session.dart';

String _str(Object? value) => value is String ? value.trim() : '';

String plainAgentText(String text) => text
    .replaceAll(
      RegExp(
        r'^[ \t]*(`{3,}|~{3,})[^\n]*\n[\s\S]*?(?:^[ \t]*\1[ \t]*$|(?![\s\S]))',
        multiLine: true,
      ),
      ' ',
    )
    .replaceAllMapped(
      RegExp(r'!?\[([^\]\n]*)\](?:\([^\n)]*\)|\[[^\]\n]*\])'),
      (m) => m[1]!,
    )
    .replaceAll(
      RegExp(
        r'^\s*(?:[>#]+\s*|[-*+]\s+|\d+[.)]\s+|(?:-{3,}|\*{3,}|_{3,})\s*$)+',
        multiLine: true,
      ),
      '',
    )
    .replaceAllMapped(
      RegExp(r'(?<!\w)(_+)(\S(?:.*?\S)?)\1(?!\w)'),
      (m) => m[2]!,
    )
    .replaceAll(RegExp(r'[`*]|~~'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String shortenAgentText(String text, int limit) {
  if (text.length <= limit) return text;
  var cut = text.lastIndexOf(' ', limit - 1);
  if (cut <= 0) {
    cut = limit - 1;
    final last = text.codeUnitAt(cut - 1);
    if (last >= 0xd800 && last <= 0xdbff) cut--;
  }
  return '${text.substring(0, cut)}…';
}

Iterable<Map> _entries(String tail, bool partial) sync* {
  for (final line in const LineSplitter().convert(tail).skip(partial ? 1 : 0)) {
    try {
      final entry = jsonDecode(line);
      if (entry is Map) yield entry;
    } on FormatException {
      // Ignore partial JSONL records.
    }
  }
}

String _assistantText(Object? message) {
  if (message is! Map || message['role'] != 'assistant') return '';
  final content = message['content'];
  if (content is! List) return '';
  for (final block in content.reversed) {
    if (block is! Map || block['type'] != 'text') continue;
    final text = plainAgentText(_str(block['text']));
    if (text.isNotEmpty) return shortenAgentText(text, 400);
  }
  return '';
}

String parseClaudeConclusion(String tail, {bool partial = false}) {
  var conclusion = '';
  for (final entry in _entries(tail, partial)) {
    if (entry['type'] != 'assistant' || entry['isSidechain'] == true) continue;
    final text = _assistantText(entry['message']);
    if (text.isNotEmpty) conclusion = text;
  }
  return conclusion;
}

String parseT3Conclusion(List items) {
  var position = -1;
  var conclusion = '';
  for (final item in items) {
    if (item is! Map || item['type'] != 'assistant_message') continue;
    final at = item['position'];
    if (at is! int || at <= position) continue;
    final text = plainAgentText(_str(item['text']));
    if (text.isEmpty) continue;
    position = at;
    conclusion = text.length <= 400 && item['textTruncated'] == true
        ? '$text…'
        : shortenAgentText(text, 400);
  }
  return conclusion;
}

AgentSession? parseClaude(Object? json, String? Function(int) processStart) {
  if (json is! Map || json['pid'] is! int) return null;
  final id = _str(json['sessionId']);
  if (id.isEmpty) return null;
  final start = processStart(json['pid'] as int);
  final expected = _str(json['procStart']);
  final state = start == null || (expected.isNotEmpty && expected != start)
      ? AgentState.stopped
      : switch (json['status']) {
          'busy' => AgentState.working,
          'idle' => AgentState.idle,
          'waiting' => AgentState.waiting,
          _ => AgentState.unknown,
        };
  return AgentSession(
    source: 'claude',
    id: id,
    agent: 'claude',
    state: state,
    title: _str(json['name']),
    cwd: _str(json['cwd']),
    detail: state == AgentState.waiting ? _str(json['waitingFor']) : '',
    ref: AgentRef('claude', 'id', id),
  );
}

AgentSession? parsePi(
  Object? header,
  String tail,
  Duration age, {
  bool partial = false,
  String previousTitle = '',
  String previousConclusion = '',
}) {
  if (age > const Duration(hours: 12) ||
      header is! Map ||
      header['type'] != 'session') {
    return null;
  }
  final id = _str(header['id']);
  if (id.isEmpty) return null;
  var title = previousTitle;
  var state = AgentState.unknown;
  var detail = '';
  var conclusion = previousConclusion;
  for (final entry in _entries(tail, partial)) {
    if (entry['type'] == 'session_info') title = _str(entry['name']);
    if (entry['type'] != 'message') continue;
    final msg = entry['message'];
    if (msg is! Map) continue;
    final text = _assistantText(msg);
    if (text.isNotEmpty) conclusion = text;
    final next = switch ((msg['role'], msg['stopReason'])) {
      ('assistant', 'stop') => AgentState.idle,
      ('assistant', 'aborted') => AgentState.stopped,
      ('assistant', 'error') => AgentState.error,
      ('assistant', 'toolUse') ||
      ('user', _) ||
      ('toolResult', _) => AgentState.working,
      _ => null,
    };
    if (next == null) continue;
    detail = next == AgentState.error ? _str(msg['errorMessage']) : '';
    state = next;
  }
  return piAtAge(
    AgentSession(
      source: 'pi',
      id: id,
      agent: 'pi',
      state: state,
      title: title,
      cwd: _str(header['cwd']),
      parentPath: _str(header['parentSession']),
      detail: detail,
      conclusion: conclusion,
      ref: AgentRef('pi', 'id', id),
    ),
    age,
  );
}

AgentSession piAtAge(AgentSession session, Duration age) =>
    session.state == AgentState.working && age.inMinutes >= 5
    ? session.withState(AgentState.stopped, inactiveMinutes: age.inMinutes)
    : session;

List<AgentSession> parseHerdr(Object? json) {
  final result = json is Map ? json['result'] : null;
  final agents = result is Map && result['type'] == 'agent_list'
      ? result['agents']
      : null;
  if (agents is! List) throw const FormatException('Expected herdr agent_list');
  return [
    for (final agent in agents)
      if (agent is Map && _str(agent['pane_id']).isNotEmpty) _herdrAgent(agent),
  ];
}

AgentSession _herdrAgent(Map json) {
  final native = json['agent_session'];
  AgentRef? ref;
  if (native is Map) {
    final kind = _str(native['kind']);
    final value = _str(native['value']);
    final agent = _str(native['agent']);
    if ((kind == 'id' || kind == 'path') &&
        value.isNotEmpty &&
        agent.isNotEmpty) {
      ref = AgentRef(agent == 'claude-code' ? 'claude' : agent, kind, value);
    }
  }
  final name = _str(json['name']);
  final display = _str(json['display_agent']);
  return AgentSession(
    source: 'herdr',
    id: _str(json['pane_id']),
    agent: display.isEmpty ? _str(json['agent']) : display,
    agentKind: _str(json['agent']),
    title: name.isEmpty ? _str(json['title']) : name,
    cwd: _str(json['cwd']),
    ref: ref,
    state: switch (json['agent_status']) {
      'idle' => AgentState.idle,
      'working' => AgentState.working,
      'blocked' => AgentState.waiting,
      'done' => AgentState.done,
      _ => AgentState.unknown,
    },
  );
}

List<AgentSession> parseOrca(Object? json, {List<AgentSession>? children}) {
  final result = json is Map && json['ok'] == true ? json['result'] : null;
  final worktrees = result is Map ? result['worktrees'] : null;
  if (worktrees is! List) {
    throw const FormatException('Expected Orca worktrees');
  }
  final sessions = <String, AgentSession>{};
  final childIds = <String>{};
  for (final tree in worktrees) {
    if (tree is! Map || tree['agents'] is! List) continue;
    void visit(Map row, {bool nested = false}) {
      final child = nested || _str(row['parentPaneKey']).isNotEmpty;
      final id = _str(row['orcaSessionId']);
      final main = row['mainAgent'];
      final state = main is Map ? main['state'] : row['state'];
      final outcome = main is Map ? main['outcome'] : null;
      final title = _str(row['conversationName']);
      final session = AgentSession(
        source: 'orca',
        id: id,
        cwd: _str(tree['path']),
        agent: _str(row['agentType']),
        title: title.isEmpty && !child ? _str(tree['displayName']) : title,
        state: switch (state) {
          'working' => AgentState.working,
          'idle' => AgentState.idle,
          'waiting' || 'blocked' || 'attention' => AgentState.waiting,
          'done' when outcome == 'cancellation' => AgentState.stopped,
          'done' when outcome == 'failure' => AgentState.error,
          'done' => AgentState.done,
          'stopped' => AgentState.stopped,
          'error' => AgentState.error,
          _ => AgentState.unknown,
        },
        conclusion: child
            ? ''
            : shortenAgentText(
                plainAgentText(_str(row['lastAssistantMessage'])),
                400,
              ),
      );
      if (child) {
        childIds.add(id);
        children?.add(session);
      } else if (id.isNotEmpty) {
        sessions.putIfAbsent(id, () => session);
      }
      final nestedRows = row['children'];
      if (nestedRows is List) {
        for (final item in nestedRows.whereType<Map>()) {
          visit(item, nested: true);
        }
      }
    }

    for (final row in (tree['agents'] as List).whereType<Map>()) {
      visit(row);
    }
  }
  sessions.removeWhere((id, _) => childIds.contains(id));
  return sessions.values.toList();
}

AgentSession? parseT3(
  Object? json, {
  bool pending = false,
  List<AgentSession>? children,
}) {
  if (json is Map && json['relationshipToParent'] == 'subagent') {
    children?.add(
      AgentSession(
        source: 't3',
        id: _str(json['threadId']),
        agent: _str(json['providerInstanceId']),
        title: _str(json['title']),
        cwd: _str(json['cwd']),
        state: AgentState.unknown,
      ),
    );
    return null;
  }
  if (json is! Map ||
      json['archived'] == true ||
      json['archivedAt'] != null ||
      json['snoozed'] == true) {
    return null;
  }
  final id = _str(json['threadId']);
  if (id.isEmpty) return null;
  final settled = json['settled'] == true;
  final provider = _str(json['providerInstanceId']);
  final state = pending
      ? AgentState.waiting
      : switch (json['status']) {
          'queued' ||
          'preparing' ||
          'starting' ||
          'running' => AgentState.working,
          'waiting' =>
            json['blockedOnThreadWait'] == true
                ? AgentState.working
                : AgentState.waiting,
          'completed' => settled ? AgentState.idle : AgentState.done,
          'cancelled' ||
          'interrupted' => settled ? AgentState.idle : AgentState.stopped,
          'failed' => settled ? AgentState.idle : AgentState.error,
          'idle' || 'rolled_back' => AgentState.idle,
          _ => AgentState.unknown,
        };
  return AgentSession(
    source: 't3',
    id: id,
    agent: provider.isEmpty ? 'T3 Code' : provider,
    title: _str(json['title']),
    cwd: _str(json['cwd']),
    state: state,
    ref: AgentRef('t3', 'id', id),
  );
}
