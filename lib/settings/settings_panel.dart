import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../item/info_item.dart';
import '../item/info_item_view.dart';
import '../item/item_store.dart';
import '../plugin.dart';
import '../shell/beside.dart';
import '../shell/keys.dart';
import '../shell/native.dart';
import '../shell/regions.dart';
import '../strings.dart';
import '../theme/controls.dart';
import '../theme/tokens.dart';
import 'plugin_section.dart';

/// The panel's sections, in order; the section menu lists them.
enum SettingsSection {
  language,
  display,
  shortcuts,
  text,
  window,
  automation,
  plugins;

  String get title => switch (this) {
    language => strings.language,
    display => strings.display,
    shortcuts => strings.shortcuts,
    text => strings.text,
    window => strings.window,
    automation => strings.automation,
    plugins => strings.plugins,
  };
}

/// Everything the user can change, applied as it changes: the display, the
/// prefix key and the keys after it, the font, and the minimal window.
///
/// The "Settings" header stays put while the sections scroll under it, with
/// the scroll bar showing whenever there is more to see. Given [beside],
/// the strip or list it opens from, the panel places itself beside that
/// (filling the screen-sized stack it is put in) and floats a small section
/// menu next to itself; see [SettingsLayout].
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key,
    required this.config,
    required this.native,
    required this.store,
    required this.prefixFree,
    required this.onRecordPrefix,
    required this.onClose,
    this.plugins,
    this.beside,
  });

  static double get width => 400 * OH.scale;

  /// The window the panel opens beside, in the coordinates of the stack it
  /// fills. Null draws the panel alone, sized by its parent.
  final Rect? beside;

  final ConfigStore config;
  final NativeBridge native;
  final ItemStore store;

  /// False when another app holds the prefix key.
  final bool prefixFree;

  /// True while a new prefix is being recorded: the current one has to let
  /// go of the keys meanwhile.
  final ValueChanged<bool> onRecordPrefix;
  final VoidCallback onClose;

  /// The registered plugins; their section is left out while null.
  final PluginManager? plugins;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  static const _prefix = 'prefix';

  List<DisplayInfo> _displays = const [];
  bool _autostart = false;

  /// Loaded when the font list first opens.
  List<FontName>? _fonts;
  bool _picking = false;
  String _query = '';

  /// [_prefix], a [Command], or null.
  Object? _recording;
  String? _recordHint;

  final _keys = FocusNode();
  final _search = TextEditingController();

  final _scroll = ScrollController();
  final Map<SettingsSection, GlobalKey> _titles = {
    for (final s in SettingsSection.values) s: GlobalKey(debugLabel: s.name),
  };

  /// The section the menu marks: the last whose title has scrolled up to
  /// the top quarter of the view.
  SettingsSection _current = SettingsSection.language;

  /// Set while a menu click scrolls, so the clicked section stays marked
  /// even when the panel ends before its title reaches the top.
  bool _jumping = false;

  OneHitConfig get _c => widget.config.value;

  @override
  void initState() {
    super.initState();
    widget.config.addListener(_changed);
    _scroll.addListener(_track);
    widget.native.displays().then((d) {
      if (mounted) setState(() => _displays = d);
    });
    widget.native.autostart().then((on) {
      if (mounted) setState(() => _autostart = on);
    });
  }

  @override
  void dispose() {
    widget.config.removeListener(_changed);
    if (_recording == _prefix) widget.onRecordPrefix(false);
    _keys.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Sections -----------------------------------------------------------------

  List<SettingsSection> get _sections => [
    for (final s in SettingsSection.values)
      if (s != SettingsSection.plugins ||
          (widget.plugins?.plugins.isNotEmpty ?? false))
        s,
  ];

  /// The scroll offset that brings [section]'s title to the top, less a
  /// little air; null before it is laid out.
  double? _offsetOf(SettingsSection section) {
    final box = _titles[section]!.currentContext?.findRenderObject();
    if (box == null || !_scroll.hasClients) return null;
    final reveal = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
    return reveal.offset - OH.unit * 3;
  }

  void _track() {
    if (_jumping || !_scroll.hasClients) return;
    final line = _scroll.offset + _scroll.position.viewportDimension / 4;
    var current = SettingsSection.language;
    for (final s in _sections) {
      final at = _offsetOf(s);
      if (at != null && at <= line) current = s;
    }
    if (current != _current) setState(() => _current = current);
  }

  Future<void> _jump(SettingsSection section) async {
    final at = _offsetOf(section);
    if (at == null) return;
    final position = _scroll.position;
    setState(() {
      _current = section;
      _jumping = true;
    });
    await _scroll.animateTo(
      at.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: OH.settle,
      curve: Curves.easeOutExpo,
    );
    if (mounted) _jumping = false;
  }

  void _changed() => setState(() {});

  void _set(OneHitConfig next) => widget.config.update(next);

  // Recording keys ---------------------------------------------------------

  void _record(Object target) {
    if (_recording == _prefix) widget.onRecordPrefix(false);
    setState(() {
      _recording = target;
      _recordHint = null;
    });
    if (target == _prefix) widget.onRecordPrefix(true);
    _keys.requestFocus();
  }

  void _stopRecording() {
    if (_recording == _prefix) widget.onRecordPrefix(false);
    setState(() {
      _recording = null;
      _recordHint = null;
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final target = _recording;
    if (target == null) return KeyEventResult.ignored;
    if (e is! KeyDownEvent) return KeyEventResult.handled;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      _stopRecording();
    } else if (target == _prefix) {
      final chord = Chord.pressed(e.logicalKey);
      if (chord != null) {
        _set(_c.copyWith(prefix: '$chord'));
        _stopRecording();
      } else if (keyNameOfEvent(e.logicalKey) != null) {
        setState(() => _recordHint = strings.prefixNeedsModifier);
      }
    } else if (target is Command) {
      final name = keyNameOfEvent(e.logicalKey);
      if (name != null) {
        _set(_c.bind(target, name));
        _stopRecording();
      }
    }
    return KeyEventResult.handled;
  }

  // Other settings -----------------------------------------------------------

  bool _showsOn(DisplayInfo d) =>
      _c.display == d.id ||
      (d.primary && !_displays.any((x) => x.id == _c.display));

  Future<void> _toggleAutostart() async {
    await widget.native.setAutostart(!_autostart);
    final on = await widget.native.autostart();
    if (mounted) setState(() => _autostart = on);
  }

  Future<void> _togglePicker() async {
    setState(() => _picking = !_picking);
    if (_fonts != null) return;
    final seen = <String>{};
    final fonts = [
      for (final f in await widget.native.fonts())
        if (seen.add(f.family)) f,
    ]..sort((a, b) => a.name.compareTo(b.name));
    if (mounted) setState(() => _fonts = fonts);
  }

  // Build --------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final prefix = Chord.parse(c.prefix)!;
    final recordingPrefix = _recording == _prefix;
    final prefixNote = recordingPrefix
        ? (_recordHint ?? strings.recordPrefix)
        : widget.prefixFree
        ? strings.prefixHow
        : strings.prefixTaken;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        OH.unit * 5,
        OH.unit * 5,
        OH.unit * 5,
        OH.unit * 3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                strings.settings,
                style: panelTitle.copyWith(fontSize: OH.userSize + 3),
              ),
            ),
          ),
          RoundIconButton(
            icon: Icons.close_rounded,
            label: strings.close,
            onTap: widget.onClose,
          ),
        ],
      ),
    );

    final body = RawScrollbar(
      controller: _scroll,
      // Shown whenever there is more to see, not only while scrolling: the
      // panel is taller than most screens.
      thumbVisibility: true,
      interactive: true,
      thickness: OH.unit,
      radius: const Radius.circular(OH.unit / 2),
      thumbColor: OH.inkSoft.withValues(alpha: 0.5),
      padding: const EdgeInsets.fromLTRB(0, 0, OH.unit * 1.5, OH.unit * 4),
      child: _UnderHeader(
        controller: _scroll,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(
            OH.unit * 5,
            OH.unit,
            OH.unit * 5,
            OH.unit * 5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title(SettingsSection.language),
              Wrap(
                spacing: OH.unit * 2,
                children: [
                  for (final (code, name) in [('zh', '中文'), ('en', 'English')])
                    PillToggle(
                      label: name,
                      icon: Icons.translate_rounded,
                      on: strings.code == code,
                      role: PillRole.choice,
                      onTap: () => _set(c.copyWith(language: code)),
                    ),
                ],
              ),
              const SizedBox(height: OH.unit * 6),
              _title(SettingsSection.display),
              Wrap(
                spacing: OH.unit * 2,
                runSpacing: OH.unit * 2,
                children: [
                  for (final d in _displays)
                    PillToggle(
                      label: [
                        strings.monitor(d.number),
                        '${d.width}×${d.height}',
                        if (d.primary) strings.primary,
                      ].join(' · '),
                      icon: Icons.desktop_windows_outlined,
                      on: _showsOn(d),
                      role: PillRole.choice,
                      onTap: () =>
                          _set(c.copyWith(display: d.primary ? '' : d.id)),
                    ),
                ],
              ),
              const SizedBox(height: OH.unit * 6),
              _title(SettingsSection.shortcuts),
              _Row(
                label: strings.prefix,
                child: KeyChip(
                  label: prefix.label,
                  recording: recordingPrefix,
                  semanticLabel: strings.prefix,
                  onTap: () => _record(_prefix),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: OH.unit * 2),
                child: Text(
                  prefixNote,
                  style: panelHint.copyWith(
                    color: widget.prefixFree || recordingPrefix
                        ? OH.inkSoft
                        : OH.endRing,
                  ),
                ),
              ),
              for (final command in Command.values)
                _Row(
                  label: command.label,
                  child: KeyChip(
                    label: keyLabel(c.keyFor(command)),
                    recording: _recording == command,
                    semanticLabel: command.label,
                    onTap: () => _record(command),
                  ),
                ),
              const SizedBox(height: OH.unit * 6),
              _title(SettingsSection.text),
              _Row(
                label: strings.font,
                child: _FontChip(
                  family: c.fontFamily,
                  open: _picking,
                  onTap: _togglePicker,
                ),
              ),
              if (_picking) _fontList(c),
              _Row(
                label: strings.fontSize,
                child: PillStepper(
                  label: '${c.fontSize.round()}',
                  canDown: c.fontSize > 12,
                  canUp: c.fontSize < 20,
                  onStep: (d) => _set(c.copyWith(fontSize: c.fontSize + d)),
                ),
              ),
              const SizedBox(height: OH.unit * 3),
              // A white strip on the white panel would lose its edges; the
              // grey well stands in for the desktop it sits on.
              Container(
                padding: const EdgeInsets.all(OH.unit * 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: OH.discFill,
                  borderRadius: BorderRadius.circular(OH.radius + OH.unit * 2),
                ),
                child: InfoItemView(
                  item:
                      widget.store.pinned ??
                      InfoItem(
                        id: 'sample',
                        text: strings.fontSample,
                        icon: 'notes',
                      ),
                  now: widget.store.now,
                  lifted: false,
                ),
              ),
              const SizedBox(height: OH.unit * 6),
              _title(SettingsSection.window),
              _Row(
                label: strings.onHover,
                child: PillStepper(
                  label: strings.eachWay(c.previewRadius),
                  canDown: c.previewRadius > 0,
                  canUp: c.previewRadius < 6,
                  onStep: (d) =>
                      _set(c.copyWith(previewRadius: c.previewRadius + d)),
                ),
              ),
              _Row(
                label: strings.detailHeight,
                child: PillStepper(
                  label: '${c.detailHeight.round()}',
                  canDown: c.detailHeight > 60,
                  canUp: c.detailHeight < 600,
                  onStep: (d) => _set(
                    c.copyWith(
                      detailHeight: (c.detailHeight + 20 * d).clamp(60, 600),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OH.unit * 3),
              Align(
                alignment: Alignment.centerLeft,
                child: PillToggle(
                  label: strings.startWithWindows,
                  icon: Icons.power_settings_new_rounded,
                  on: _autostart,
                  onTap: _toggleAutostart,
                ),
              ),
              const SizedBox(height: OH.unit * 6),
              _title(SettingsSection.automation),
              Align(
                alignment: Alignment.centerLeft,
                child: PillToggle(
                  label: strings.allowApi,
                  icon: Icons.hub_rounded,
                  on: c.apiEnabled,
                  onTap: () => _set(c.copyWith(apiEnabled: !c.apiEnabled)),
                ),
              ),
              const SizedBox(height: OH.unit * 2),
              Text(strings.allowApiHint, style: panelHint),
              if (widget.plugins case final plugins?)
                PluginSection(
                  manager: plugins,
                  titleKey: _titles[SettingsSection.plugins],
                ),
            ],
          ),
        ),
      ),
    );

    final panel = Focus(
      focusNode: _keys,
      onKeyEvent: _onKey,
      child: Container(
        width: SettingsPanel.width,
        decoration: panelDecoration,
        // Keeps the scrolling sections inside the rounded corners.
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (box.hasBoundedHeight) Flexible(child: body) else body,
            ],
          ),
        ),
      ),
    );

    final beside = widget.beside;
    if (beside == null) return panel;
    return CustomMultiChildLayout(
      delegate: SettingsLayout(target: beside),
      children: [
        LayoutId(
          id: SettingsLayout.panel,
          child: FocusTraversalGroup(
            child: HitRegion(radius: OH.unit * 5, child: panel),
          ),
        ),
        LayoutId(
          id: SettingsLayout.menu,
          child: FocusTraversalGroup(
            child: HitRegion(
              radius: OH.unit * 5,
              child: SectionMenu(
                sections: [for (final s in _sections) (s.title, s == _current)],
                onPick: (i) => _jump(_sections[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _title(SettingsSection section) =>
      PanelSection(section.title, key: _titles[section]);

  Widget _fontList(OneHitConfig c) {
    final fonts = _fonts;
    final q = _query.trim().toLowerCase();
    final options = <FontName>[
      (family: '', name: strings.defaultFont(OH.face)),
      for (final f in fonts ?? const <FontName>[])
        if (q.isEmpty ||
            f.name.toLowerCase().contains(q) ||
            f.family.toLowerCase().contains(q))
          f,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: OH.unit * 2),
      padding: const EdgeInsets.all(OH.unit * 2),
      decoration: BoxDecoration(
        color: OH.discFill,
        borderRadius: BorderRadius.circular(OH.unit * 3),
      ),
      child: Column(
        children: [
          TextField(
            controller: _search,
            autofocus: true,
            style: panelBody,
            cursorColor: OH.ink,
            onChanged: (t) => setState(() => _query = t),
            decoration: InputDecoration(
              isDense: true,
              hintText: strings.searchFonts,
              hintStyle: panelBody.copyWith(color: OH.inkSoft),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 18 * OH.scale,
                color: OH.inkSoft,
              ),
              filled: true,
              fillColor: OH.ground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OH.unit * 2),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: OH.unit * 2),
          SizedBox(
            height: 216 * OH.scale,
            child: fonts == null
                ? Center(child: Text(strings.loadingFonts, style: panelHint))
                : ListView.builder(
                    itemCount: options.length,
                    itemExtent: 36 * OH.scale,
                    itemBuilder: (context, i) {
                      final f = options[i];
                      final on = f.family == c.fontFamily;
                      return InkWell(
                        onTap: () => _set(c.copyWith(fontFamily: f.family)),
                        borderRadius: BorderRadius.circular(OH.unit * 2),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OH.unit * 3,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  f.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: panelBody.copyWith(
                                    fontFamily: f.family.isEmpty
                                        ? OH.face
                                        : f.family,
                                  ),
                                ),
                              ),
                              if (on)
                                Icon(
                                  Icons.check_rounded,
                                  size: 18 * OH.scale,
                                  color: OH.ink,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Places the settings panel beside [target] (as [BesideDelegate] does) and
/// its section menu beside the panel, vertically centred on it. The menu
/// takes the panel's left side when it fits there clear of [target] and the
/// screen edge, else the right side; with no room on either, the roomier
/// side, kept on screen.
class SettingsLayout extends MultiChildLayoutDelegate {
  SettingsLayout({required this.target});

  final Rect target;

  static const panel = 'panel';
  static const menu = 'menu';

  @override
  void performLayout(Size size) {
    const edge = BesideDelegate.edge;
    final panelSize = layoutChild(
      panel,
      BoxConstraints.loose(
        Size(size.width, math.max(0, size.height - 2 * edge)),
      ),
    );
    final at = BesideDelegate(target: target)
        .getPositionForChild(size, panelSize);
    positionChild(panel, at);
    if (!hasChild(menu)) return;
    final menuSize = layoutChild(menu, BoxConstraints.loose(size));
    positionChild(menu, menuAt(size, at & panelSize, menuSize, target));
  }

  /// Where the menu goes for a panel at [panel] opened beside [target].
  static Offset menuAt(Size screen, Rect panel, Size menu, Rect target) {
    const edge = BesideDelegate.edge;
    const gap = BesideDelegate.gap;
    final double y = (panel.center.dy - menu.height / 2).clamp(
      edge,
      math.max(edge, screen.height - menu.height - edge),
    );
    final left = Offset(panel.left - gap - menu.width, y);
    final right = Offset(panel.right + gap, y);
    bool fits(Offset o) {
      final r = o & menu;
      return r.left >= edge &&
          r.right <= screen.width - edge &&
          !r.overlaps(target.inflate(gap / 2));
    }

    if (fits(left)) return left;
    if (fits(right)) return right;
    final x = panel.left >= screen.width - panel.right ? left.dx : right.dx;
    final double kept = x.clamp(
      edge,
      math.max(edge, screen.width - menu.width - edge),
    );
    return Offset(kept, y);
  }

  @override
  bool shouldRelayout(SettingsLayout old) => old.target != target;
}

/// The small floating card that lists the settings' sections. A click,
/// Enter or Space scrolls the panel to one; the section in view is the ink
/// pill. Narrator reads it as a named group of buttons, the current one
/// selected.
class SectionMenu extends StatelessWidget {
  const SectionMenu({super.key, required this.sections, required this.onPick});

  /// Each section's title and whether it is the one in view.
  final List<(String, bool)> sections;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: strings.sectionMenu,
      child: Container(
        decoration: panelDecoration,
        padding: const EdgeInsets.all(OH.unit * 2),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (title, on)) in sections.indexed) ...[
                if (i > 0) const SizedBox(height: OH.unit / 2),
                Pressable(
                  onTap: () => onPick(i),
                  selected: on,
                  child: AnimatedContainer(
                    duration: OH.quick,
                    height: 32 * OH.scale,
                    padding: const EdgeInsets.symmetric(
                      horizontal: OH.unit * 3,
                    ),
                    alignment: Alignment.centerLeft,
                    decoration: ShapeDecoration(
                      color: on ? OH.ink : OH.ground,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      title,
                      maxLines: 1,
                      style: panelBody.copyWith(color: on ? OH.ground : OH.ink),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades the top edge of the scrolling sections once they have moved, so
/// a row slides softly under the fixed header instead of being sliced by it.
class _UnderHeader extends StatelessWidget {
  const _UnderHeader({required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  static const double _fade = OH.unit * 4;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: child,
    builder: (context, child) {
      // The mask stays in the tree either way, so the scroll view under it
      // is never rebuilt; at rest it is fully opaque.
      final moved = controller.hasClients && controller.offset > 0;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(moved ? 0x00000000 : 0xFF000000),
            const Color(0xFF000000),
          ],
          stops: [0, (_fade / bounds.height).clamp(0.0, 1.0)],
        ).createShader(bounds),
        child: child,
      );
    },
  );
}

/// A label on the left, its control on the right.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: OH.unit),
    child: Row(
      children: [
        Expanded(child: Text(label, style: panelBody)),
        child,
      ],
    ),
  );
}

/// The current font, written in itself.
class _FontChip extends StatelessWidget {
  const _FontChip({
    required this.family,
    required this.open,
    required this.onTap,
  });

  final String family;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      label: strings.font,
      child: Container(
        height: 32 * OH.scale,
        constraints: BoxConstraints(maxWidth: 220 * OH.scale),
        padding: const EdgeInsets.only(left: OH.unit * 3, right: OH.unit * 2),
        decoration: BoxDecoration(
          color: OH.discFill,
          borderRadius: BorderRadius.circular(16 * OH.scale),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                family.isEmpty ? strings.defaultShort : family,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: panelBody,
              ),
            ),
            const SizedBox(width: OH.unit),
            Icon(
              open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 18 * OH.scale,
              color: OH.ink,
            ),
          ],
        ),
      ),
    );
  }
}
