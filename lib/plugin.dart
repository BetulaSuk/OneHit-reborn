import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'item/info_item.dart';
import 'item/item_store.dart';
import 'strings.dart';

/// A drop zone shown around the window while an item is dragged by long
/// press. Dropping the item on it applies the zone's tag.
class TagZone {
  const TagZone({
    required this.id,
    required this.label,
    required this.icon,
    required this.onDrop,
    this.square = false,
    this.activeLabel,
  });

  final String id;
  final String label;
  final IconData icon;

  /// Square zones are taller (the time zone); the rest are pills.
  final bool square;

  /// Label for the dragged item when it differs from [label], e.g. "Float"
  /// for an item that is already sunk. The built-in zones use it to follow
  /// the language setting.
  final String Function(InfoItem item)? activeLabel;

  final void Function(TagDropContext context) onDrop;
}

/// What a zone can do with the item dropped on it.
class TagDropContext {
  TagDropContext({
    required this.store,
    required this.item,
    required this.openTimeDial,
  });

  final ItemStore store;
  final InfoItem item;

  /// Opens the ring dial for setting the item's countdown.
  final VoidCallback openTimeDial;
}

// ---------------------------------------------------------------------------
// The plugin contract. Shared by the plugin host (backend) and the settings
// panel and item view (frontend); see docs/plugins.md. Change it only by
// agreement: both sides build against exactly this file.
// ---------------------------------------------------------------------------

/// Extension point. Plugins are registered in `main.dart`. A plugin can add
/// tag zones, show switches in Settings, and show items of its own through
/// [PluginHost.show]. Per-item plugin data belongs in [InfoItem.extra],
/// which is saved with the item.
abstract class OneHitPlugin {
  /// Stable id: the key of its section in `config.json` (`plugins.<id>`),
  /// its data folder, and the owner mark on its items.
  String get id;

  /// Title of its section in Settings; reads [strings] so it follows the
  /// language setting.
  String get name;

  /// One line under [name] in Settings saying what the plugin does.
  String get description;

  List<TagZone> get zones => const [];

  /// Switches shown under the plugin's name in Settings while it is on.
  List<PluginSwitch> get switches => const [];

  /// Extra glyphs for the plugin's own items, by the names its
  /// [PluginNotice.icon]s use. They are not offered in the editor palette.
  Map<String, IconData> get icons => const {};

  /// Pictures for the plugin's own items, by the names its
  /// [PluginNotice.icon]s use, e.g. an agent's logo. Drawn in the item's
  /// disc in place of a glyph; a name found here wins over [icons].
  Map<String, ImageProvider> get images => const {};

  /// Called when the plugin is turned on (at startup when it already is).
  void attach(PluginHost host) {}

  /// Called when it is turned off or the app quits. The host removes the
  /// plugin's items afterwards.
  void detach() {}
}

/// What a plugin gets from OneHit. One host per plugin.
abstract class PluginHost {
  ItemStore get store;

  /// The plugin's section of `config.json`, including the values of its
  /// [PluginSwitch]es by key. A copy: change it through [saveSettings].
  Map<String, Object?> get settings;

  void saveSettings(Map<String, Object?> settings);

  /// `…\dev.onehit\onehit\plugins\<id>\`, created on first use, for files
  /// the plugin keeps to itself (tokens, caches).
  Directory get dataDir;

  /// Declares every item the plugin wants shown right now; the host makes
  /// the plugin's items match. Call it again whenever the set changes.
  ///
  /// - A new [PluginNotice.key] adds an item after the others (it never
  ///   takes the strip) and, if [PluginNotice.alert], announces it.
  /// - A known key updates the item's text, icon and tone.
  /// - A key left out removes its item.
  /// - An item the user deleted stays away until its [PluginNotice.sig]
  ///   changes; one the user sank stays sunk and quiet until then, and
  ///   floats back and alerts again when it does.
  void show(List<PluginNotice> notices);

  /// Reads [text] out through Narrator.
  void announce(String text);
}

/// One item a plugin wants shown. See [PluginHost.show].
@immutable
class PluginNotice {
  const PluginNotice({
    required this.key,
    required this.text,
    required this.tone,
    required this.sig,
    this.icon = 'notes',
    this.alert = true,
    this.body,
    this.expand = false,
  });

  /// Stable within the plugin, e.g. `claude:<session id>`.
  final String key;
  final String text;

  /// A name from [OneHitPlugin.icons] or [itemIcons].
  final String icon;
  final PluginTone tone;

  /// Shown in the alert rows beside the strip while not pinned.
  final bool alert;

  /// The state this notice reports. A dismissal holds until it changes.
  final String sig;

  /// More lines under [text], seen when the item is expanded (the detail
  /// card): e.g. the session's title and what it last said. The host stores
  /// the item's text as `text`, a newline, then `body`; one-line views show
  /// only the first line, and Narrator reads only [text]. A change to
  /// [body] alone updates quietly: no alert, no re-raise.
  final String? body;

  /// Adds the item expanded (the detail tag). Only on first add; the
  /// user's later choice stands.
  final bool expand;
}

/// How a plugin item is drawn. Each maps onto an existing state colour
/// (DESIGN.md: hue only ever says running, paused or ended).
enum PluginTone {
  /// Waiting on the user: the paused look.
  attention,

  /// Stopped or failed: the ended look.
  stopped,

  /// Finished, nothing wrong: no hue.
  done,
}

/// The keys a plugin-owned item carries in [InfoItem.extra]. Written by the
/// host only.
abstract final class PluginExtra {
  static const plugin = 'plugin';
  static const key = 'key';
  static const tone = 'tone';
  static const alert = 'alert';
  static const sig = 'sig';
}

/// The tone of a plugin-owned item; null for every other item.
PluginTone? pluginTone(InfoItem item) =>
    PluginTone.values.asNameMap()[item.extra[PluginExtra.tone]];

/// Whether a plugin item asks for an alert row.
bool isPluginAlert(InfoItem item) => item.extra[PluginExtra.alert] == true;

/// A boolean the plugin offers in Settings, stored in its section of
/// `config.json` under [key].
class PluginSwitch {
  const PluginSwitch({
    required this.key,
    required this.label,
    this.defaultValue = true,
    this.note,
  });

  final String key;

  /// Reads [strings] so it follows the language setting.
  final String Function() label;
  final bool defaultValue;

  /// Live status under the switch ("Connected", "Not found", why a source
  /// cannot be read). Null or an empty string shows nothing.
  final ValueListenable<String?>? note;
}

/// The registered plugins, for the settings panel. Notifies when a plugin
/// is turned on or off or a switch changes.
abstract class PluginManager implements Listenable {
  List<OneHitPlugin> get plugins;

  bool isEnabled(String id);

  /// Attaches or detaches the plugin and saves the choice.
  void setEnabled(String id, bool on);

  /// The switch's saved value, or its [PluginSwitch.defaultValue].
  bool switchValue(String pluginId, String key);

  void setSwitch(String pluginId, String key, bool value);
}

/// The default tags from the product concept.
List<TagZone> builtInZones() => [
  TagZone(
    id: 'sink',
    label: strings.sink,
    icon: Icons.swap_vert_rounded,
    activeLabel: (item) => item.sunk ? strings.float : strings.sink,
    onDrop: (c) => c.store.setSunk(c.item, !c.item.sunk),
  ),
  TagZone(
    id: 'time',
    label: strings.countdown,
    icon: Icons.timer_rounded,
    square: true,
    activeLabel: (_) => strings.countdown,
    onDrop: (c) => c.openTimeDial(),
  ),
  TagZone(
    id: 'detail',
    label: strings.expand,
    icon: Icons.unfold_more_rounded,
    activeLabel: (item) => item.detail ? strings.collapse : strings.expand,
    onDrop: (c) => c.store.setDetail(c.item, !c.item.detail),
  ),
];
