<p align="center">
  <img src="docs/assets/icon.png" width="96" alt="OneHit 图标">
</p>

<h1 align="center">OneHit</h1>

<p align="center">
  一键唤起的轻量信息缓存区：Windows 上始终置顶的浮窗，把你接下来要用的那条信息留在眼前。
</p>

<p align="center">
  <a href="README.md">English</a> · <b>中文</b>
</p>

<p align="center">
  <img src="docs/assets/zh/strip.png" width="384" alt="静止的浮窗：已结束的提醒在计时中的条目上方">
  <img src="docs/assets/zh/hover.png" width="384" alt="悬停时显示前后的条目">
</p>

在这里，信息和任务是同一种东西：一条信息就是一行文字、一个图标和若干标签。倒计时画成一圈
展开在信息胶囊里的“健身圆环”：计时中是青柠绿，暂停是琥珀黄，结束后整条变红。

## 下载

从 [Releases](https://github.com/BetulaSuk/OneHit-reborn/releases) 下载
`OneHit-<版本>-windows-x64.zip`，解压到任意位置，运行 `onehit.exe`。需要 64 位
Windows 10 或 11。请保持文件在一起：exe 需要旁边的 DLL 和 `data` 文件夹。

## 功能

[`docs/top-idea.md`](docs/top-idea.md) 里的设想已全部实现。

| 位置 | 操作 | 效果 |
| --- | --- | --- |
| 浮窗 | 悬停 | 上下渐显相邻的信息，浮窗本身不动。靠近屏幕上下边缘时，行会排到有空间的一侧；在底部时列表向上展开 |
| 浮窗 | 滚轮 / 左键 / 中键 | 翻看 / 置顶一条信息 / 回到置顶的那条 |
| 浮窗 | 点击时间 | 暂停或继续倒计时 |
| 浮窗 | 右键一条信息 | 就地编辑文字（Enter 保存，Shift+Enter 换行，Esc 取消；清空文字会恢复原来的内容，新建后留空的信息会被移除） |
| 浮窗 | 点击新建栏 | 新建一条信息并进入编辑 |
| 浮窗 | 拖动 | 移动浮窗，位置会保存 |
| 浮窗 | 双击 | 打开列表（最高半屏） |
| 提醒行 | 点击 / 点击它的图标 | 把这条信息显示到浮窗 / 下沉它。悬停在提醒行上不会打开预览 |
| 列表 | 中键 | 回到顶部 |
| 列表 | 双击标题栏 | 缩回浮窗（Esc 或角上的按钮也可以） |
| 列表 | 双击或右键一条信息 | 在该行旁打开侧边编辑器：文字、图标、标签、删除。它跟随该行，该行滚出视野后关闭 |
| 浮窗或列表 | 长按并拖动信息 | 窗口变暗，周围出现标签区，拖到上面即添加标签 |
| 标签：下沉 / 上浮 | 放下 | 把信息沉到底部（变淡，计时暂停），或浮回来 |
| 标签：倒计时 | 放下 | 打开圆环表盘：拖动旋钮，或在圆环（±5 分钟）、小时（±1 小时）、分钟（±1 分钟）上滚动；也可以按 ↑ / ↓（±1 分钟）；一圈一小时，最多 12 小时；可选提醒或计时器。Enter 设定，Esc 取消 |
| 标签：展开 / 收起 | 放下 | 置顶的浮窗下方展开详细卡片，显示全文（靠近底部时整体上移以完整显示，就地编辑也一样） |
| 任意信息 | 拖入图片文件或图片链接 | 设为该信息的图标（居中裁成 128 px） |
| 任意信息 | 拖入或粘贴文字 | 追加到信息文字后面（未选中信息时粘贴会新建一条） |
| 窗口 | 粘贴图片（Ctrl+V） | 替换选中信息的图标 |

Timer 只在该信息置顶时计时；Reminder 一直计时；下沉的信息暂停。未置顶的已结束 Reminder
会作为提醒行停在浮窗上方，插件的提醒也一样。提醒行最多显示 6 行，其余的排队等候，显示为
“+N”，有行离开时依次补上。

<p align="center">
  <img src="docs/assets/zh/drag.png" width="537" alt="拖动信息时出现标签区">
</p>
<p align="center">
  <img src="docs/assets/zh/list.png" width="300" alt="列表窗口">
  <img src="docs/assets/zh/dial.png" width="480" alt="设定倒计时的圆环表盘">
</p>

系统窗口覆盖所选显示器的工作区，但只有画出来的部分接收鼠标（原生点击区域），桌面其余部分照常可用。

### 托盘图标

OneHit 在通知区域里（Windows 可能先把它收在 `^` 后面的隐藏图标中）。

- **左键：** 显示浮窗并让它接收键盘。
- **右键：** 设置…、关于 OneHit（版本、前缀键、数据文件夹）、隐藏浮窗 / 显示浮窗、退出。

### 快捷键

先按前缀键（默认 `Ctrl+Alt+O`），再在 3 秒内按一个键。等待期间浮窗旁会列出可用的键。
松开修饰键后，按列表中的键即可执行对应命令。其他键和带修饰键的快捷键会正常传给当前程序。

| 键 | 作用 |
| --- | --- |
| `H` | 显示或隐藏 OneHit |
| `L` | 打开或关闭列表 |
| `N` | 新建信息并进入编辑 |
| `E` | 编辑当前信息（浮窗里显示的那条） |
| `V` | 把剪贴板里的文字或图片存为新信息 |
| `T` | 给当前信息打开倒计时表盘 |
| `P` | 暂停或继续当前信息的倒计时 |
| `J` / `K` | 下一条 / 上一条信息 |
| `S` | 设置 |

如果前缀键已被其他程序占用，设置面板会用红字提示，在那里录一个新的即可。

### 键盘、讲述人、触屏和笔

- **键盘：** Tab 在列表各行、新建栏，以及侧边编辑器、表盘和设置里的控件之间移动；Enter 或空格触发。
  只有用键盘时才显示焦点框。在列表某行上按 Enter 会打开它的侧边编辑器并直接进入文字输入；Esc
  关闭编辑器，焦点回到该行。在提醒行上按 Enter 或空格把它显示到浮窗；下一个 Tab 停在该行的图标上，
  按下即下沉。
- **讲述人：** 信息会读出文字和剩余时间，倒计时结束时讲述人会播报。
- **触屏和笔：** 点一下浮窗打开预览，拖动来翻看；5 秒不碰就收起。按住信息再松开即编辑（相当于右键），
  按住并移动则拖到标签区。笔的侧键相当于右键。
- **缩放：** 跟随 Windows 设置 → 辅助功能 → 文本大小；在缩放比例不同的显示器之间也保持清晰；
  显示器重新接上后会回到原来那块屏幕。精确式触摸板可以像滚轮一样翻看浮窗和表盘。

### 设置

<img src="docs/assets/zh/settings.png" width="441" align="right" alt="设置面板">

从托盘菜单打开，或按前缀键再按 `S`。改动即时生效并保存。面板旁浮着一个分区菜单（在左侧，
左侧放不下时在右侧），点一下跳到对应分区；“设置”标题固定不动，各分区在它下面滚动，旁边有滚动条。

- **语言：** 中文或 English。没选之前跟随 Windows 显示语言。
- **显示器：** OneHit 显示在哪块屏幕上，浮窗保持相对位置。
- **快捷键：** 录制新的前缀键（需要带 Ctrl、Alt、Shift 或 Win），以及修改每个动作的键。
  选了别的动作正在用的键时，两者互换。
- **文字：** 字体（任意已安装字体，可搜索）和字号（12–20），带实时预览。
- **浮窗：** 悬停预览前后各显示几条、展开高度、开机时启动。
- **自动化：** 允许这台电脑上的脚本和 AI 助手连接（默认关闭）。
- **插件：** 逐个开关插件，并选择它关注什么（默认全部关闭）。见[编程助手](#编程助手)。

<br clear="right">

### 数据与配置

保存在 `%APPDATA%\dev.onehit\onehit\`：

- `items.json`：所有信息，包括图标和倒计时状态。
- `state.json`：浮窗上次的位置。
- `config.json`：设置面板写入的内容。也可以手动编辑，改完重启 OneHit。
- `api.json`：本地 API 开启时的端口和令牌。
- `plugins\<id>\`：插件自己保存的文件，例如编程助手插件与 T3 Code 的连接。

| 键 | 默认值 | 含义 |
| --- | --- | --- |
| `previewRadius` | `2` | 悬停时浮窗上下各显示几条（0–6） |
| `detailHeight` | `160` | 详细卡片的高度（60–600） |
| `prefix` | `"ctrl+alt+o"` | `ctrl` / `alt` / `shift` / `win` 中的一个或多个，加一个键名 |
| `keys` | 见上表 | 动作 → 键名，动作有 `toggle`、`list`、`create`、`edit`、`paste`、`time`、`pause`、`next`、`previous`、`settings` |
| `display` | `""` | Windows 显示器名，如 `\\.\DISPLAY1`；为空或缺失表示主屏 |
| `fontFamily` | `""` | 字体名；为空表示 Segoe UI Variable Display |
| `fontSize` | `15` | 信息文字字号（12–20）；时间大三分之一 |
| `language` | `""` | `"zh"` 或 `"en"`；为空跟随 Windows 显示语言 |
| `apiEnabled` | `false` | 为脚本和 AI 助手提供本地 API |
| `plugins` | `{}` | 按插件 id：`enabled` 和它的各个开关，如 `{"agents": {"enabled": true, "remind.done": false}}` |

键名包括 `a`–`z`、`0`–`9`、`f1`–`f12`、`space`、`enter`、`tab`、`backspace`、
`insert`、`delete`、`home`、`end`、`pageup`、`pagedown`、`left`、`up`、`right`、
`down`，以及 `` ` - = [ ] \ ; ' , . / ``。无效的值会回退到默认值。删除数据文件即可再次看到
首次运行的提示（按当时的语言写入）。

### API 与 MCP

这台电脑上的脚本和 AI 助手可以通过本地 HTTP API 读取和修改信息，也可以通过 MCP
服务器（`onehit-mcp.exe`，与 `onehit.exe` 在同一目录）连接，任何 MCP 客户端都能运行它。
在设置 → 自动化中开启后，把它添加到客户端：

```powershell
claude mcp add onehit -- "C:\path\to\OneHit\onehit-mcp.exe"
```

新建的信息排在其他信息之后，不会占用浮窗。工具、接口和设计说明见
[`docs/api.md`](docs/api.md)（英文）。

### 编程助手

如果你在用编程助手（coding agent），OneHit 可以替你盯着它们的会话，需要你时提醒你。
在设置 → 插件 → 代理中开启。它读取：

- 这台电脑上的 **Claude Code** 会话；
- 最近 12 小时内有变化的 **pi** 会话；
- **herdr** 的各个窗格，也就覆盖了 Codex、Gemini、OpenCode 等 herdr 能识别的助手（如果 herdr
  以管理员身份运行，请用 `--allow-unelevated-clients` 启动它的 server）；
- 本机 **Orca** 的聊天和终端会话（默认关闭；先打开 Orca，再开启此开关）；
- **T3 Code** 的会话线程（默认关闭；第一次打开时，默认浏览器会打开 T3 的页面，请你批准只读访问。
  如果 T3 的网页端先要求登录，可以用 `t3 auth pairing create` 生成的配对令牌。访问有效期 30 天；
  要重新登录，关闭再打开 T3 Code 开关即可）。

某个来源读不到时，设置里它的说明会写明原因；T3 Code 会区分无法访问、拒绝访问和回复格式无法识别。

会话只在需要你时才显示为一条信息，恢复工作或关闭后自动消失：

| 会话 | 信息 |
| --- | --- |
| 等你回答或批准 | 琥珀色，像暂停的倒计时 |
| 停止或出错 | 红色，像结束的倒计时 |
| 完成了这一轮 | 无颜色 |

每条信息带有助手或会话来源的图标，出现时已展开：卡片里是会话的
标题和助手给你的最后一条消息，并随会话的状态和消息实时更新。Orca 和 T3 Code 只提醒主对话的状态，
已识别的子代理和本机会话副本不会单独提醒。herdr 窗格与关联的本机会话共用一张卡片。
新出现的会像结束的提醒一样停在浮窗旁边，讲述人会读出来。在插件的开关里选择要提醒哪几种。
下沉或删除一条，就能让它安静，直到这个会话的状态再次变化。OneHit 只读取，不会替你回答、
切换或停止任何助手。各个来源读取什么、状态如何判断，见 [`docs/plugins.md`](docs/plugins.md)（英文）。

### 插件

插件实现 `OneHitPlugin`（`lib/plugin.dart`），并加入 `lib/main.dart` 里的 `plugins` 列表。
它可以提供标签选区、设置里自己的一组开关，以及自己的信息：把当前想显示的全部内容交给
`PluginHost.show`，由 OneHit 负责增加、更新和删除，并保留用户的删除和下沉。见
[`docs/plugins.md`](docs/plugins.md)（英文）。

## 从源码构建

需要 Flutter 3.47+ 及 Windows 桌面支持。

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

发布版在 `build\windows\x64\runner\Release\`。

## 目录结构

代码结构见 [英文 README 的 Layout 一节](README.md#layout)。界面文字集中在
`lib/strings.dart`，中英文并排。

## 文档

- [`docs/top-idea.md`](docs/top-idea.md)：最初的产品设想。
- [`docs/api.md`](docs/api.md)：本地 API 与 MCP 服务器的配置、参考和设计决策（英文）。
- [`docs/plugins.md`](docs/plugins.md)：如何写插件，以及编程助手插件如何读取各个助手（英文）。
- [`PRODUCT.md`](PRODUCT.md)：用户、目的、约束和原则（英文）。
- [`DESIGN.md`](DESIGN.md)：设计系统“The Unrolled Ring”：颜色、字体、布局、组件和规则（英文）。
  机器可读版本是 [`.impeccable/design.json`](.impeccable/design.json)。
