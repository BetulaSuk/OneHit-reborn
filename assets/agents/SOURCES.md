# Agent marks

Each file is the agent's official mark alone, lifted from an official icon and
centred on a 256 × 256 transparent square. Nothing is added. OneHit uses only
the alpha channel: it draws each mark as a silhouette in the item's ink colour,
like a glyph (DESIGN.md, the Borrowed State Rule). The colour stored in a file
is the mark's colour in its source, kept so the files stay readable on their
own.

| File | Mark | Source | How it was cut |
| --- | --- | --- | --- |
| `claude.png` | Claude (for Claude Code) | Installed Claude desktop app (Microsoft Store package `Claude_18.19841.1.0_x64__pzs8sxrjxfjjc`), `app/resources/app.asar` → `.vite/renderer/about_window/assets/icon-BhGhQuZm.png` (512 px app icon) | The white spark lifted off its clay tile by brightness, filled with the tile's clay. |
| `codex.png` | OpenAI Codex | Installed Codex app (Microsoft Store package `OpenAI.Codex_26.1120.6357.0_x64__2p2nqsd0c76g0`), `assets/Square44x44Logo.targetsize-256_altform-lightunplated.png` | Already the mark on transparent; alpha kept, recentred. |
| `t3.png` | T3 Code | Installed T3 Code (Beta), `resources/server.asar` → `apps/server/dist/client/icon-512x512.png` (the app's own web icon) | The "T3" letters lifted off the black tile by brightness. |
| `herdr.png` | herdr | Official site, <https://herdr.dev/live/icons/herdr.png> (160 px), the icon herdr.dev shows for itself | The dark ram lifted off the cream tile by darkness; the tile's rim left out. |
| `pi.png` | pi, the coding agent (pi-mono) | Official site favicon, <https://pi.dev/favicon.svg> | The SVG's three paths rasterised exactly, in its `#111111`. |

Fetched on 2026-12-02.
