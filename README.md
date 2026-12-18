<p align="center">
  <img src="docs/assets/icon.png" width="96" alt="OneHit icon">
</p>

<h1 align="center">OneHit</h1>

<p align="center">
  An always-on-top floating strip for Windows that keeps the one piece of
  information you need next in view.
</p>

<p align="center">
  <b>English</b> · <a href="README.zh-CN.md">中文</a>
</p>

<p align="center">
  <img src="docs/assets/en/strip.png" width="384" alt="The strip at rest: an ended reminder above a running timer">
  <img src="docs/assets/en/hover.png" width="384" alt="Hovering the strip shows the neighbouring items">
</p>

Information and tasks are the same thing here: an item is a line of text, an
icon, and tags. A countdown is drawn as an Activity-style ring unrolled into
the item's pill: lime while running, amber while paused, solid red when it
ends.

## Download

Get `OneHit-<version>-windows-x64.zip` from
[Releases](https://github.com/BetulaSuk/OneHit-reborn/releases), unzip it
anywhere, and run `onehit.exe`. Windows 10 or 11, 64-bit. Keep the files
together: the exe needs the DLLs and the `data` folder next to it.

## Features

Everything in [`docs/top-idea.md`](docs/top-idea.md) is built.

| Where | What you do | What happens |
| --- | --- | --- |
| Strip | Hover | Neighbouring items fade in above and below; the strip stays put. Near the top or bottom of the screen the rows go to the side with room, and at the bottom the list runs upward |
| Strip | Wheel / left click / middle click | Scroll / pin an item / return to the pinned one |
| Strip | Click the time | Pause or resume the countdown |
| Strip | Right click an item | Edit its text in place (Enter saves, Shift+Enter new line, Esc cancels; clearing the text puts the old text back, and a new item left empty is removed) |
| Strip | Click the add slot | Creates an item and opens it for editing |
| Strip | Drag | Moves the window; the position is saved |
| Strip | Double click | Opens the list (at most half the screen high) |
| Alert row | Click / click its icon | Brings its item to the strip / sinks it. Hovering an alert row does not open the preview |
| List | Middle click | Scrolls back to the top |
| List | Double click the header | Shrinks back to the strip (so does Esc or the corner button) |
| List | Double click or right click an item | Opens the side editor beside its row: text, icon palette, tags, delete. It follows the row and closes for good once the row scrolls out of view |
| Strip or list | Long press and drag an item | The window dims and tag zones appear around it; drop on one to apply it |
| Tag: Sink / Float | Drop | Sinks the item to the bottom (dimmed, timer paused), or floats it back |
| Tag: Countdown | Drop | Opens the ring dial: drag the knob, scroll the ring (±5 min), hours (±1 h) or minutes (±1 min); ↑ / ↓ (±1 min); one lap per hour, up to 12 h; Reminder or Timer. Enter sets, Esc cancels |
| Tag: Expand / Collapse | Drop | The pinned strip grows a detail card with the full text (raised to fit when the strip is near the bottom, as is the inline editor) |
| Any item | Drop an image file or image URL on it | It becomes the item's icon (centre-cropped to 128 px) |
| Any item | Drop or paste text | Appended to the item's text (with nothing selected, a paste creates a new item) |
| Window | Paste an image (Ctrl+V) | Replaces the selected item's icon |

Timers run only while their item is pinned; Reminders always run; sunk items
pause. An ended Reminder that is not pinned stays above the strip as an alert
row, as do plugin alerts. At most six alert rows show; the rest wait behind a
"+N" mark and step in as rows leave.

<p align="center">
  <img src="docs/assets/en/drag.png" width="537" alt="Dragging an item shows the tag zones">
</p>
<p align="center">
  <img src="docs/assets/en/list.png" width="300" alt="The list window">
  <img src="docs/assets/en/dial.png" width="480" alt="The ring dial for setting a countdown">
</p>

The OS window covers the chosen display's work area, but only the drawn
surfaces take the mouse (a native click region), so the rest of the desktop
stays usable.

### Tray icon

OneHit sits in the notification area (Windows may first put it in the hidden
icons behind `^`).

- **Left click:** shows the strip and gives it the keyboard.
- **Right click:** Settings…, About OneHit (version, the prefix, the data
  folder), Hide / Show OneHit, Quit.

### Shortcuts

Press the prefix, `Ctrl+Alt+O` by default, then one key within 3 seconds. A
panel beside the strip lists the keys while it waits. Release the modifiers
and press a listed key to run its command. Other keys and modified shortcuts
pass through to the app that has focus.

| Key | Action |
| --- | --- |
| `H` | Hide or show OneHit |
| `L` | Open or close the list |
| `N` | New item, open for editing |
| `E` | Edit the current item (the one in the strip) |
| `V` | Clipboard text or image as a new item |
| `T` | Open the countdown dial for the current item |
| `P` | Pause or resume the current item's countdown |
| `J` / `K` | Next / previous item |
| `S` | Settings |

If another app already holds the prefix, the settings panel says so in red;
record a different one there.

### Keyboard, Narrator, touch and pen

- **Keyboard:** Tab moves through the list rows, the add slot, and the
  controls in the side editor, dial and settings; Enter or Space activates
  them. A focus ring shows only while you use the keyboard. Enter on a list
  row opens its side editor with the text ready to type; Esc closes it and
  puts focus back on the row. On an alert row, Enter or Space brings its
  item to the strip; the next Tab stop is the row's icon, which sinks it.
- **Narrator:** items read as their text and the time left, and Narrator
  announces a countdown that ends.
- **Touch and pen:** tap the strip to open the preview and drag it to
  scroll; it closes after 5 seconds untouched. Hold an item and lift to edit
  it (what a right click does), or hold and move to drag it to the tag
  zones. The pen's barrel button works as a right click.
- **Scaling:** OneHit follows Windows Settings → Accessibility → Text size,
  stays sharp across monitors with different scaling, and goes back to its
  display when that display is plugged in again. Precision touchpads scroll
  the strip and the dial like a wheel.

### Settings

<img src="docs/assets/en/settings.png" width="441" align="right" alt="The settings panel">

Open them from the tray menu or with the prefix then `S`. Changes apply at
once and are saved. A section menu floats beside the panel (on its left, or
its right when there is no room) and jumps to a section; the "Settings"
header stays put while the sections scroll under it, beside a scroll bar.

- **Language:** 中文 or English. Until you pick one, OneHit follows the
  Windows display language.
- **Display:** which display OneHit shows on. The strip keeps its relative
  spot.
- **Shortcuts:** record a new prefix (it needs Ctrl, Alt, Shift or Win),
  and change the key for each action. Taking a key another action uses
  swaps them.
- **Text:** the font (any installed family, searchable) and size (12–20),
  with a live preview.
- **Strip:** how many rows the hover preview shows before and after, the
  expanded height, and start with Windows.
- **Automation:** let scripts and AI agents on this computer connect (off by
  default).
- **Plugins:** turn each plugin on or off and choose what it watches (all off
  by default). See [Coding agents](#coding-agents).

<br clear="right">

### Data and config

Saved under `%APPDATA%\dev.onehit\onehit\`:

- `items.json`: the items, including icons and countdown state.
- `state.json`: the strip's last position.
- `config.json`: what the settings panel writes. Editing it by hand works
  too; restart OneHit afterwards.
- `api.json`: the local API's port and token, while the API is on.
- `plugins\<id>\`: files a plugin keeps to itself, such as the T3 Code
  connection of the coding agents plugin.

| Key | Default | Meaning |
| --- | --- | --- |
| `previewRadius` | `2` | Items shown above and below the strip on hover (0–6) |
| `detailHeight` | `160` | Height of the detail card (60–600) |
| `prefix` | `"ctrl+alt+o"` | One or more of `ctrl` / `alt` / `shift` / `win`, then a key name |
| `keys` | see above | Action → key name, for `toggle`, `list`, `create`, `edit`, `paste`, `time`, `pause`, `next`, `previous`, `settings` |
| `display` | `""` | Windows display name such as `\\.\DISPLAY1`; empty or missing means the primary display |
| `fontFamily` | `""` | Font family; empty means Segoe UI Variable Display |
| `fontSize` | `15` | Item text size (12–20); the time is a third larger |
| `language` | `""` | `"zh"` or `"en"`; empty follows the Windows display language |
| `apiEnabled` | `false` | Serve the local API for scripts and AI agents |
| `plugins` | `{}` | Per plugin id: `enabled` and its switches, e.g. `{"agents": {"enabled": true, "remind.done": false}}` |

Key names are `a`–`z`, `0`–`9`, `f1`–`f12`, `space`, `enter`, `tab`,
`backspace`, `insert`, `delete`, `home`, `end`, `pageup`, `pagedown`, `left`,
`up`, `right`, `down`, and `` ` - = [ ] \ ; ' , . / ``. Bad values fall back to
the defaults. Delete the data files to see the first-run tips again (they are
written in the language in effect).

### API and MCP

Scripts and AI agents on this computer can read and change items through a
local HTTP API, or through an MCP server (`onehit-mcp.exe`, next to
`onehit.exe`) that any MCP client can run. Turn it on under Settings →
Automation, then add it to your client:

```powershell
claude mcp add onehit -- "C:\path\to\OneHit\onehit-mcp.exe"
```

New items wait behind the others rather than taking over the strip. See
[`docs/api.md`](docs/api.md) for the tools, routes and design.

### Coding agents

If you run coding agents, OneHit can watch their sessions and tell you when
one needs you. Turn it on under Settings → Plugins → Agents. It reads:

- **Claude Code** sessions on this computer,
- **pi** sessions changed in the last 12 hours,
- **herdr** panes, which also covers Codex, Gemini, OpenCode and the other
  agents herdr recognises (if herdr runs as administrator, start its server
  with `--allow-unelevated-clients`),
- **Orca** chat and terminal sessions on this computer (open Orca, then enable
  its switch; off by default),
- **T3 Code** threads (off until you turn it on; the first time, your default
  browser opens T3's page to approve read-only access. If T3's web app asks
  you to sign in first, a pairing token from `t3 auth pairing create` works.
  Access lasts 30 days; to sign in again, turn T3 Code off and back on).

Each source's note in Settings says what is wrong when it cannot read, for
T3 Code whether it could not be reached, refused access, or replied in a way
OneHit does not understand.

A session shows up as an item only while it needs you, and goes away once it
is working again or closed:

| The session | The item |
| --- | --- |
| Waits for your answer or approval | Amber, like a paused countdown |
| Stopped, or failed | Red, like an ended countdown |
| Finished its turn | Plain |

Each item carries an icon for the agent or its source and
arrives expanded: its card shows the session's title and the agent's last
message to you, and follows the session's state and message as they change.
OneHit shows only the main Orca or T3 conversation’s status, not its known
subagents or matching local sessions. A linked herdr pane shares its session’s card.
New ones stand beside the strip like an ended reminder, and Narrator reads
them out. Choose which of the four to be reminded about under the plugin's
switches. Sink an item to quiet it, or delete it, until that session's state
changes. OneHit only reads: it never answers, focuses or stops an agent. See
[`docs/plugins.md`](docs/plugins.md) for what each source reads and how
states are worked out.

### Plugins

A plugin implements `OneHitPlugin` (`lib/plugin.dart`) and is added to the
`plugins` list in `lib/main.dart`. It can add tag zones, switches in its own
Settings section, and items of its own: it hands `PluginHost.show` the full
set it wants shown, and OneHit adds, updates and removes them, keeping the
user's deletions and sinks. See [`docs/plugins.md`](docs/plugins.md).

## Build from source

Requires Flutter 3.47+ with Windows desktop support.

```bash
flutter pub get
```

```bash
flutter run -d windows
```

```bash
flutter test
```

```bash
flutter build windows --release
```

The release build lands in `build\windows\x64\runner\Release\`.

## Layout

```
lib/
  main.dart                     startup: load data, place the window on the chosen display, plugins
  config.dart                   config.json options, shortcut actions, ConfigStore
  strings.dart                  every piece of UI text, in Chinese and English
  plugin.dart                   the plugin contract: OneHitPlugin, PluginHost, notices, tones; TagZone, built-in tags
  plugin_host.dart              PluginHub: turns plugins on and off, reconciles their items
  plugins/agents/               the coding agents plugin: sources, parsers, monitor, T3 Code MCP + OAuth
  api/item_api.dart             the local API's routes and validation
  api/api_server.dart           its HTTP server: loopback, token, who may call
  theme/tokens.dart             design tokens: geometry, state colours, type, motion
  theme/controls.dart           panel surface and controls shared by the editor and settings
  item/                         the item component, independent of the windows
    info_item.dart              InfoItem and TimeTag (countdown derived from the wall clock)
    item_store.dart             item list, 1 Hz tick, Timer/Reminder rules, edits
    storage.dart                JSON files in the app support folder
    info_item_view.dart         the pill: icon disc, text, time cell, LapPainter
    item_cards.dart             detail card, inline editor, add slot
    item_gestures.dart          click / double click / right click / long press / move, for mouse, touch and pen
    icon_image.dart             image file, URL or clipboard → 128 px icon
  shell/                        the screen-sized window that hosts everything
    shell.dart                  state: mini/list, selection, tag drag, dial, panels, drops, paste, tray, shortcuts
    regions.dart                HitRegion widgets → native click region
    native.dart                 bridge to the runner: click region, drops, tray, prefix, displays, fonts, autostart
    keys.dart                   key names, virtual-key codes, prefix chords
    prefix_hint.dart            the key list shown after the prefix
  settings/settings_panel.dart  the settings panel
  settings/plugin_section.dart  the Plugins section, drawn from each plugin's switches
  settings/about_panel.dart     the about panel and app mark
  mini_window/mini_window.dart  the strip: hover preview, scroll, pin, inline edit
  list_window/list_window.dart  the list and its side-editor layer
  editor/side_editor.dart       the side editor
  tags/tag_layer.dart           tag zones and the dragged item
  tags/time_dial.dart           the ring dial
mcp/bin/onehit_mcp.dart         the MCP server: a stdio bridge to the local API (its own package)
windows/runner/native_bridge.*  click region, OLE drop target, tray icon, prefix hotkey and keyboard hook,
                                display placement and DPI, font list, start with Windows
test/                           countdown rules, JSON, store, config, key bindings, zone layout, editor keys, API, MCP,
                                plugin host and UI, agent parsers and monitor
docs/assets/                    the icon and the README screenshots (en/, zh/)
```

## Docs

- [`docs/top-idea.md`](docs/top-idea.md): the original product concept (Chinese).
- [`docs/api.md`](docs/api.md): the local API and MCP server: setup, reference, and design decisions.
- [`docs/plugins.md`](docs/plugins.md): writing a plugin, and how the coding agents plugin reads each agent.
- [`PRODUCT.md`](PRODUCT.md): users, purpose, constraints, principles.
- [`DESIGN.md`](DESIGN.md): the design system ("The Unrolled Ring"): colours, type,
  layout, components, and rules. Its machine-readable sidecar is
  [`.impeccable/design.json`](.impeccable/design.json).
