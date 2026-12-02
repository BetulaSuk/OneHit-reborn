---
name: OneHit
description: One pinned line on the desktop, its countdown drawn as an Activity ring unrolled into a pill.
colors:
  ground: "#ffffff"
  ink: "#111114"
  ink-soft: "#55555e"
  disc-fill: "#f0f0f3"
  run-track: "#edf9d9"
  run-lap: "#a3e635"
  run-over: "#6cc417"
  pause-track: "#fff2cf"
  pause-lap: "#ffc233"
  pause-over: "#f59e0b"
  pause-ink: "#7a4e00"
  end-ring: "#e0123f"
  end-ink: "#ffffff"
  end-track: "#fde2e8"
  add-ink: "#157a32"
  add-fill: "#e7f8ea"
typography:
  title:
    fontFamily: "Segoe UI Variable Display, Segoe UI, Microsoft YaHei UI"
    fontSize: "20px"
    fontWeight: 700
    lineHeight: 1
    fontFeature: "tnum"
  body:
    fontFamily: "Segoe UI Variable Display, Segoe UI, Microsoft YaHei UI"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.2
    letterSpacing: "-0.1px"
rounded:
  pill: "26px"
  disc: "18px"
spacing:
  unit: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  margin: "24px"
components:
  strip:
    backgroundColor: "{colors.ground}"
    textColor: "{colors.ink}"
    typography: "{typography.body}"
    rounded: "{rounded.pill}"
    padding: "0 16px 0 8px"
    width: "320px"
    height: "52px"
  strip-running:
    backgroundColor: "{colors.run-track}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
  strip-paused:
    backgroundColor: "{colors.pause-track}"
    textColor: "{colors.pause-ink}"
    rounded: "{rounded.pill}"
  strip-ended:
    backgroundColor: "{colors.end-ring}"
    textColor: "{colors.end-ink}"
    rounded: "{rounded.pill}"
  lap-running:
    backgroundColor: "{colors.run-lap}"
    rounded: "{rounded.pill}"
    height: "52px"
  lap-running-overflow:
    backgroundColor: "{colors.run-over}"
    rounded: "{rounded.pill}"
    height: "52px"
  lap-paused:
    backgroundColor: "{colors.pause-lap}"
    rounded: "{rounded.pill}"
    height: "52px"
  lap-paused-overflow:
    backgroundColor: "{colors.pause-over}"
    rounded: "{rounded.pill}"
    height: "52px"
  icon-disc:
    backgroundColor: "{colors.disc-fill}"
    textColor: "{colors.ink}"
    rounded: "{rounded.disc}"
    size: "36px"
  sink-disc:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.ground}"
    rounded: "{rounded.disc}"
    size: "36px"
  queue-mark:
    backgroundColor: "{colors.ground}"
    textColor: "{colors.ink-soft}"
    typography: "{typography.title}"
    rounded: "{rounded.pill}"
    height: "24px"
    width: "36px"
  time-cell:
    textColor: "{colors.ink}"
    typography: "{typography.title}"
  time-cell-paused:
    textColor: "{colors.pause-ink}"
    typography: "{typography.title}"
  time-cell-ended:
    textColor: "{colors.end-ink}"
    typography: "{typography.title}"
  add-slot:
    backgroundColor: "{colors.add-fill}"
    textColor: "{colors.add-ink}"
    typography: "{typography.body}"
    rounded: "{rounded.pill}"
    width: "320px"
    height: "52px"
---

# Design System: OneHit

<!-- impeccable:design-map -->
Name: OneHit
Colors: primary: run-track #edf9d9; secondary: pause-track #fff2cf; tertiary: end-ring #e0123f; neutral: ground #ffffff; primary: run-lap #a3e635; primary: run-over #6cc417 (+10 more in the sidecar)
Fonts: Segoe UI Variable Display (title, body)
Spacing: unit 4px, sm 8px, md 12px, lg 16px, margin 24px
Radius: pill 26px, disc 18px
North Star: "The Unrolled Ring"
Rules:
- The State-Only Colour Rule. Hue appears only to say running, paused or ended (plus the green add affordance).
- The Borrowed State Rule. A plugin item borrows a state's look and never brings its own hue: attention is the paused look (amber track, amber ink and glyph), stopped is the ended look (solid red, white ink, red track when faded), done is an untimed white pill. A hand-set countdown wins. Expanded, the card stays Pill White and the tone stays on its strip. A plugin's mark (an agent's logo) is a silhouette in the glyph's ink, never its brand colour.
- The Three-Step State Rule. Every state has a track, a lap and an overflow lap in one hue.
- The Pale-Toward-Track Rule. A preview row fades by lerping its lap colours toward that state's own track and fading its ink.
- The One-Weight-Per-Line Rule. Item text stays at 400.
- The Still Digits Rule. Any countdown or clock figure uses tabular figures.
- The One Lift Rule. Among the pills, only the pinned strip casts a shadow.
- The Six Alerts Rule. At most six alert rows show; the rest wait, in order, behind a flat "+N" Soft Ink pill on the disc column. An alert row's disc is its own button that sinks the item: hovered, pressed or focused it turns ink and shows the sink arrow.
Elevation:
- Lift: 0 8px 24px rgba(0,0,0,0.12), 0 1px 3px rgba(0,0,0,0.08)
- Lap cap (Flutter drawShadow, elevation 2, #00000033): the end of the first-hour lap.
- Overflow cap (Flutter drawShadow, elevation 3, #00000055): the end of the overflow lap.
Don't:
- Don't make the window dark or follow the OS theme; the pill is always light.
- Don't let it read as a sticky note (便利贴) or a shrunken todo app (待办 App 缩小版): no checkboxes, no paper or tape, no list chrome, header or footer.
- Don't add dividers or borders between or inside pills; the add slot's outline is the only stroke.
- Don't set item text above weight 400 in this font stack; CJK and Latin weights split.
- Don't use colour decoratively or on untimed items, except a plugin item's borrowed state.
Do:
- Do keep every length a multiple of the 4px unit, and every surface a full pill or circle.
- Do express state only through the track, lap and overflow-lap triplet of its hue, and switch the whole strip's hue on a state change.
- Do keep the ground near-opaque (at least 94% alpha) in preview rows, and fade ink and pale laps toward their own track instead.
- Do set countdown figures at 20px, weight 700, with tabular figures, and item text at 15px, weight 400.
- Do reserve the Lift shadow for the pinned strip.
Full: .impeccable/design-full.md (read a section when you need its detail)
