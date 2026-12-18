enum AgentState { working, waiting, done, idle, stopped, error, unknown }

class AgentRef {
  const AgentRef(this.agent, this.kind, this.value);
  final String agent, kind, value;

  (String, String, String) get _identity => (
    agent.toLowerCase(),
    kind,
    kind == 'path'
        ? value.replaceAll('\\', '/').toLowerCase()
        : value.toLowerCase(),
  );
  @override
  bool operator ==(Object other) =>
      other is AgentRef && other._identity == _identity;
  @override
  int get hashCode => _identity.hashCode;
}

class AgentSession {
  const AgentSession({
    required this.source,
    required this.id,
    required this.agent,
    required this.state,
    this.title = '',
    this.agentKind = '',
    this.cwd = '',
    this.detail = '',
    this.condition,
    this.conclusion = '',
    this.ref,
    this.transcriptPath,
    this.parentPath = '',
    this.lastActivity,
    this.inactiveMinutes,
  });

  final String source, id, agent, agentKind, title, cwd, detail, conclusion;
  final AgentState state;
  final AgentRef? ref;
  final String? transcriptPath, condition;
  final String parentPath;
  final DateTime? lastActivity;
  final int? inactiveMinutes;
  String get key => '$source:$id';

  AgentSession withState(
    AgentState state, {
    AgentSession? from,
    String? condition,
    String? conclusion,
    String? transcriptPath,
    DateTime? lastActivity,
    int? inactiveMinutes,
  }) => AgentSession(
    source: source,
    id: id,
    agent: agent,
    agentKind: agentKind,
    state: state,
    title: title,
    cwd: cwd,
    detail: from?.detail ?? detail,
    condition: from == null ? condition ?? this.condition : from.condition,
    ref: ref,
    transcriptPath: transcriptPath ?? this.transcriptPath,
    parentPath: parentPath,
    lastActivity: lastActivity ?? this.lastActivity,
    inactiveMinutes: from == null
        ? inactiveMinutes ?? this.inactiveMinutes
        : from.inactiveMinutes,
    conclusion: conclusion ?? this.conclusion,
  );
}
