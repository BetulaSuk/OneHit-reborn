# OneHit plugins

Plugins add tag zones, Settings switches, or items of their own. They run inside
OneHit, not as separate programs. Register a `OneHitPlugin` in `lib/main.dart`;
its interface is in `lib/plugin.dart`. Plugins are off until enabled in
**Settings → Plugins**.

## Write a plugin

Give it a stable `id`, a name and description, and any `PluginSwitch`es it
needs. Use `note` to report a source's live status. Switches use their declared
defaults when absent from `config.json`, which stores values under `plugins.<id>`:

```json
{
  "plugins": {
    "agents": { "enabled": true, "source.t3": false, "remind.done": false }
  }
}
```

`attach(host)` starts the plugin. Read `host.settings` for a copy of its
settings and use `host.saveSettings` to write them. `host.dataDir` creates the
plugin's private folder under `%APPDATA%\dev.onehit\onehit\plugins\<id>` on first
use. Stop timers and listeners in `detach()`; the host removes the plugin's
items afterwards. Register item glyphs in `icons` and pictures (for example,
`AssetImage`s for logos) in `images`. Prefix names with the plugin ID to avoid
collisions. An image wins over a glyph with the same name; the glyph is the
fallback if the picture fails to load.

### Show items

Pass the full current set to `host.show`, not just what changed:

| Notice | What OneHit does |
| --- | --- |
| New `key` | Adds an item behind the others, without taking over the strip. `alert` also announces it through Narrator. |
| Existing `key` | Updates text, icon, tone and alert metadata in place. |
| Key left out | Removes the item. |
| User deleted it | Leaves it out until that key's `sig` changes. The dismissal lives in memory. |
| User sank it | Keeps it sunk and updates it quietly. A different `sig` floats it again and announces it if `alert` is set. |

Put the headline in `text` and any extra lines in `body`. The host stores
`text`, a newline and `body`, but Narrator reads only `text`. Set `expand: true`
to add the item with its detail tag on; later notices leave the user's choice
alone. A notice's `sig` describes the condition, not the wording. A title edit,
body update or language change should not undo the user's acknowledgment or
trigger a new announcement. Off-strip floating
items with `alert: true` appear beside ended reminders; pinned and sunk items
do not. The host writes the owner, key, tone, alert flag and signature to
`InfoItem.extra` through `ItemStore`, so changes save and repaint.

## Agents

Turn on **Settings → Plugins → Agents** to watch Claude Code, pi, herdr, Orca
and T3 Code. Choose which sources to watch and whether to remind on waiting,
stopped, error or done. Orca and T3 Code are off by default. None of these sources prompts,
answers, focuses or terminates an agent.

| Source | What OneHit reads | How it classifies sessions |
| --- | --- | --- |
| Claude Code (2 s) | `%USERPROFILE%\.claude\sessions\*.json`. The PID and its Windows creation time must match. | `busy` → working; `idle` → idle; `waiting` → waiting, with the reported reason. A file left behind by a dead or reused PID → stopped. A file that goes away produces no reminder. |
| pi (5 s) | `%USERPROFILE%\.pi\agent\sessions\**\*.jsonl` modified within 12 hours. Reads the session header and the last 64 KiB. Sidecars are ignored. | Last assistant `stop` → idle. `toolUse`, user or tool-result activity → working for five minutes, then stopped with the idle time. `aborted` → stopped; `error` → error with its message. |
| herdr (5 s) | `herdr agent list`. The server recognizes Codex, Gemini, OpenCode and other agents. | `idle` → idle; `working` → working; `blocked` → waiting; `done` → done; `unknown` stays unknown. |
| Orca (5 s) | `orca worktree ps --limit 1000 --environment local --json` against the running local Orca runtime. | Uses the main agent’s state, not the combined workspace or child state. Unknown states stay quiet. |
| T3 Code (5 s) | Local MCP, using the running server's `userdata/server-runtime.json` under `T3CODE_HOME` or `%USERPROFILE%\.t3`. | See below. Subagents, archived and snoozed threads are skipped. |

| T3 thread state | What OneHit sees |
| --- | --- |
| `queued`, `preparing`, `starting`, `running`, or `waiting` on a thread wait | Working, unless the pending-request list shows a question |
| `waiting` other than a thread wait, or a pending question | Waiting |
| Unsettled `completed` | Done |
| Unsettled `interrupted` or `cancelled` | Stopped |
| Unsettled `failed` | Error |
| `idle`, `rolled_back`, or the above terminal states after settling | Idle |

**One item per session.** A herdr pane can refer to a native Claude Code or pi
session by session ID or transcript path. OneHit resolves relative paths
against the pane's working directory and normalizes Windows separators and
case. Without a usable reference, it matches only if exactly one session of
the same agent kind and working directory was active in the last five minutes.
The native card keeps its title, reply and logo unless a host owns the session.

**Hosted sessions.** Only the main Orca or T3 conversation controls its card.
Child rows and matching local copies (including linked herdr panes and pi
descendants) do not contribute reminders or reply text. Matching uses IDs,
titles and working directories when available. An unnamed native session of
the same agent in the same folder can be mistaken for a hosted one. Unlinked
sessions may still appear separately. Independent main conversations keep
their own IDs even when their titles match.

**Done means we saw the work.** A session OneHit first sees idle stays quiet.
If observed work finishes in idle (even after a wait), OneHit remembers the
completion until the session changes state or disappears. Explicit `done` from
herdr and Orca, and T3’s unsettled completion, count even on the first poll. A new
state or pending question can raise a card again; an updated reply alone
refreshes it quietly.

### Read a session's details

New agent items start expanded. The logo identifies the agent (not its state),
while the headline and tone communicate the state. The body includes the full
title if the headline shortens it, the latest visible assistant text when
available, and a waiting reason if the source reports one. The excerpt is plain
text, at most 400 characters, without code fences, tool calls or thinking.

| Source | Title and last reply |
| --- | --- |
| Claude Code | `name` from the session JSON, and the last assistant text block from `.claude/projects/<encoded cwd>/<sessionId>.jsonl`. |
| pi | `session_info.name` and the last assistant text block from the JSONL tail. |
| herdr | Agent name (or pane title if unnamed); no reply on its own. A matched Claude Code or pi session supplies its title and reply. |
| Orca | Session title (or workspace name) and the last reply excerpt Orca returns. |
| T3 Code | Thread title from `t3_thread_list`; latest visible assistant message in the newest 20 message items returned by `t3_thread_read`. If history is unavailable, the title still shows. |

Claude Code and pi compare the last 64 KiB of each transcript (plus pi's
session header) before reusing cached excerpts. An older reply may be
unavailable on the first poll. T3 reads messages when a thread enters a
reminder state or its listed revision or pending questions change.

### Connect Orca

Open Orca, then turn on **Settings → Plugins → Agents → Orca**. OneHit uses
the Orca CLI (`orca.exe` on Windows) and does not start Orca or use remote
pairing credentials. Orca may list completed sessions in sleeping workspaces.
OneHit checks up to 1,000 workspaces per poll. A cancelled main turn counts
as stopped and a failed one as an error. If a child finishes while the main
conversation is still working, OneHit stays quiet.

### Connect T3 Code

With T3 running, turn on **Settings → Plugins → Agents → T3 Code**. OneHit uses
Windows `ShellExecuteW` with the `open` verb to open T3's approval page in your
default browser. Approve read-only access there and return to OneHit; the
callback page can be closed. If the browser cannot be opened, the switch shows
an error immediately. Otherwise the request times out after five minutes.
OneHit does not open the browser at startup or automatically renew a connection.
To retry or reconnect, turn the T3 Code switch off and back on.

OneHit uses T3's MCP interface, not its database. It discovers the OAuth
endpoints and requests only `orchestration:read`, using PKCE and a temporary
loopback callback. It calls `t3_thread_list`, `t3_pending_request` (list), and
`t3_thread_read` (`messages`, only for top-level threads). It does not request a
broader scope if either questions or history are refused.

OneHit uses the MCP protocol version returned by `initialize` (the live
server returned `2025-06-18`) on subsequent requests. T3's JSON tool replies
put `threads` and `nextCursor`, `requestIds`, or message `items` in
`structuredContent`. A T3 switch note distinguishes an unreachable server,
refused access (turn the switch off and on to sign in again), and an
unrecognized reply. If only questions or history are refused, the note says
which is missing and OneHit still lists threads.

The token is stored in the plugin data folder in `t3-token.json` for at most
30 days. Turning off the T3 Code switch deletes that file and requests token
revocation when the server is reachable. Turning off the whole plugin pauses
all sources without changing the individual switch settings.

### Known limits

- **Elevated herdr server.** A normal OneHit process cannot read it unless it
  was started with `--allow-unelevated-clients`. Restart `herdr server` with
  that flag if you want OneHit to connect; OneHit does not elevate itself.
- **pi's file is not a presence signal.** Five minutes without a new entry can
  mean a long tool call rather than a stopped process. A title outside the
  tail is only available if OneHit read it before it moved out of the tail.
- **T3 approvals are not pending questions.** An approval visible only in
  Claude Code or herdr won't trigger a reminder for a matched T3 conversation. If the read scope is refused by the
  pending-request tool, OneHit leaves T3 waiting detection off rather than
  widening the scope.
- **Tokens are local files.** Programs running as you may be able to read
  them. OneHit does not log tokens or send them to non-loopback hosts.
