import 'package:flutter/material.dart';

import '../plugin.dart';
import '../strings.dart';
import '../theme/controls.dart';
import '../theme/tokens.dart';

/// The Plugins section of Settings: each plugin's name and description
/// with an on/off switch and, while it is on, its own switches with their
/// live notes. Knows nothing about any one plugin. Hidden when there are
/// none.
class PluginSection extends StatelessWidget {
  const PluginSection({super.key, required this.manager, this.titleKey});

  final PluginManager manager;

  /// On the section's title, so Settings' section menu can scroll to it.
  final Key? titleKey;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: manager,
    builder: (context, _) {
      final plugins = manager.plugins;
      if (plugins.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: OH.unit * 6),
          PanelSection(strings.plugins, key: titleKey),
          for (final (i, p) in plugins.indexed) ...[
            if (i > 0) const SizedBox(height: OH.unit * 4),
            _plugin(p),
          ],
        ],
      );
    },
  );

  Widget _plugin(OneHitPlugin p) {
    final on = manager.isEnabled(p.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchRow(
          label: p.name,
          note: p.description,
          strong: true,
          on: on,
          onTap: () => manager.setEnabled(p.id, !on),
        ),
        if (on && p.switches.isNotEmpty)
          // Indented under the plugin's name: they belong to it, and an
          // indent says so without a rule or a box.
          Padding(
            padding: const EdgeInsets.only(left: OH.unit * 4, top: OH.unit),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final s in p.switches) _switch(p, s)],
            ),
          ),
      ],
    );
  }

  Widget _switch(OneHitPlugin p, PluginSwitch s) {
    final value = manager.switchValue(p.id, s.key);
    Widget row(String? note) => SwitchRow(
      label: s.label(),
      note: note,
      on: value,
      onTap: () => manager.setSwitch(p.id, s.key, !value),
    );
    final note = s.note;
    if (note == null) return row(null);
    return ValueListenableBuilder<String?>(
      valueListenable: note,
      builder: (context, text, _) => row(text),
    );
  }
}

/// A label with a switch at its end and an optional note under it. The
/// whole row takes a click; Tab stops on the switch, where Enter or Space
/// flips it and the focus ring hugs it. Narrator reads the label, the
/// state, then the note.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.note,
    this.strong = false,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  /// Shown under the label when non-empty.
  final String? note;

  /// A plugin's own row: its name in bold.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final hasNote = note != null && note.isNotEmpty;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: true,
        toggled: on,
        label: label,
        hint: hasNote ? note : null,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: OH.unit),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(
                            label,
                            style: strong
                                ? panelBody.copyWith(
                                    fontWeight: FontWeight.w700,
                                  )
                                : panelBody,
                          ),
                        ),
                      ),
                      const SizedBox(width: OH.unit * 3),
                      FocusRing(
                        onActivate: onTap,
                        child: _Track(on: on),
                      ),
                    ],
                  ),
                  if (hasNote)
                    // Kept to the label's column, clear of the switch.
                    Padding(
                      padding: EdgeInsets.only(
                        top: OH.unit / 2,
                        bottom: OH.unit,
                        right: OH.unit * 3 + _Track.width,
                      ),
                      child: ExcludeSemantics(
                        child: Text(note, style: panelHint),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The switch itself: ink when on, Disc Grey when off, a round knob that
/// slides between. No hue: a setting is not a state.
class _Track extends StatelessWidget {
  const _Track({required this.on});

  final bool on;

  static double get width => 40 * OH.scale;

  @override
  Widget build(BuildContext context) {
    final knob = 16 * OH.scale;
    return AnimatedContainer(
      duration: OH.quick,
      curve: Curves.easeOutExpo,
      width: width,
      height: 24 * OH.scale,
      padding: EdgeInsets.all(OH.unit * OH.scale),
      decoration: ShapeDecoration(
        color: on ? OH.ink : OH.discFill,
        shape: const StadiumBorder(),
      ),
      child: AnimatedAlign(
        duration: OH.quick,
        curve: Curves.easeOutExpo,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: knob,
          height: knob,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? OH.ground : OH.inkSoft,
          ),
        ),
      ),
    );
  }
}
