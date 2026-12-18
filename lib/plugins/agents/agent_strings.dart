import '../../strings.dart';
import 'agent_session.dart';

String get t3ApprovalNote =>
    strings.pick('请在浏览器中批准只读访问。', 'Approve read-only access in your browser.');
String get agentsName => strings.pick('代理', 'Agents');
String get agentsDescription => strings.pick(
  '提醒需要你关注的编程代理。',
  'See when a coding agent needs your attention.',
);

String sourceLabel(String id) => switch (id) {
  'claude' => 'Claude Code',
  'pi' => 'pi',
  'herdr' => 'herdr',
  'orca' => 'Orca',
  't3' => 'T3 Code',
  _ => id,
};

String remindLabel(AgentState state) => switch (state) {
  AgentState.waiting => strings.pick('等待时提醒', 'Remind when waiting'),
  AgentState.stopped => strings.pick('停止时提醒', 'Remind when stopped'),
  AgentState.error => strings.pick('出错时提醒', 'Remind on error'),
  AgentState.done => strings.pick('完成时提醒', 'Remind when done'),
  _ => '',
};

String statePhrase(AgentState state) => switch (state) {
  AgentState.waiting => strings.pick('等待你的输入', 'waiting for you'),
  AgentState.stopped => strings.pick('已停止', 'stopped'),
  AgentState.error => strings.pick('出错', 'failed'),
  AgentState.done => strings.pick('已完成', 'done'),
  _ => '',
};

String inactivePhrase(int minutes) =>
    strings.pick('已 $minutes 分钟无活动', 'no activity for $minutes min');

// Stable reason codes let the Settings notes follow the current language.
enum SourceIssue {
  missing,
  elevated,
  offline,
  auth,
  browser,
  expired,
  unreadable,
  questions,
  t3Unreachable,
  t3Refused,
  t3Response,
  t3History,
}

String sourceNote(SourceIssue? issue, int count) => switch (issue) {
  SourceIssue.missing => strings.pick('未找到', 'Not found'),
  SourceIssue.elevated => strings.pick(
    '请用 --allow-unelevated-clients 重启 herdr server。',
    'Restart herdr server with --allow-unelevated-clients.',
  ),
  SourceIssue.offline => strings.pick('未连接', 'Not connected'),
  SourceIssue.auth => strings.pick(
    '未能连接。关闭再打开 T3 Code 开关可重试。',
    'Could not connect. Turn T3 Code off and back on to try again.',
  ),
  SourceIssue.browser => strings.pick(
    '无法打开浏览器。关闭再打开 T3 Code 开关可重试。',
    'Could not open the browser. Turn T3 Code off and back on to try again.',
  ),
  SourceIssue.expired => strings.pick(
    '未连接或连接已过期。关闭再打开 T3 Code 开关可连接。',
    'Not connected or connection expired. Turn T3 Code off and back on to connect.',
  ),
  SourceIssue.unreadable => strings.pick(
    '暂时无法读取。',
    'Could not read this source right now.',
  ),
  SourceIssue.t3Unreachable => strings.pick(
    '无法访问 T3 Code。',
    'Could not reach T3 Code.',
  ),
  SourceIssue.t3Refused => strings.pick(
    'T3 Code 拒绝了访问。关闭再打开 T3 Code 开关可重新登录。',
    'T3 Code refused access. Turn T3 Code off and back on to sign in again.',
  ),
  SourceIssue.t3Response => strings.pick(
    'OneHit 无法识别 T3 Code 的回复格式。',
    'T3 Code responded in a format OneHit does not understand.',
  ),
  SourceIssue.t3History => strings.pick(
    '已连接，但 T3 Code 拒绝读取消息记录。关闭再打开 T3 Code 开关可重新登录。',
    'Connected, but T3 Code refused message history. Turn T3 Code off and back on to sign in again.',
  ),
  SourceIssue.questions => strings.pick(
    '已连接，但只读令牌无法查看待答问题。',
    'Connected; the read-only token cannot see pending questions.',
  ),
  null => strings.pick('已连接 · $count 个会话', 'Connected · $count sessions'),
};
