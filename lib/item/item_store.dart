import 'dart:async';

import 'package:flutter/foundation.dart';

import '../plugin.dart';
import 'info_item.dart';

/// Ordered item list plus the once-a-second clock that drives countdowns.
///
/// The first floating item is the pinned one the minimal window shows.
/// Every mutation goes through this class so it can save and notify.
class ItemStore extends ChangeNotifier {
  ItemStore(List<InfoItem> items, {this.onSave}) : _items = items {
    _apply(DateTime.now());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  final List<InfoItem> _items;
  late final Timer _clock;
  DateTime now = DateTime.now();

  /// Called after every content change (not on clock ticks).
  final void Function(ItemStore store)? onSave;

  /// Every item, floating ones first, each group in list order.
  List<InfoItem> get all => [...visible, ..._items.where((i) => i.sunk)];

  /// Items that may appear in the minimal window, in list order.
  List<InfoItem> get visible => [
    for (final i in _items)
      if (!i.sunk) i,
  ];

  InfoItem? get pinned {
    for (final i in _items) {
      if (!i.sunk) return i;
    }
    return null;
  }

  /// Ended reminders and plugin alerts outside the strip.
  List<InfoItem> get alerts {
    final top = pinned;
    return [
      for (final i in _items)
        if (!i.sunk &&
            i != top &&
            (isPluginAlert(i) ||
                (i.time?.kind == TimeKind.reminder &&
                    i.time!.state(now) == TimeState.ended)))
          i,
    ];
  }

  InfoItem? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<Map<String, Object?>> toJson() => [
    for (final i in _items) i.toJson(DateTime.now()),
  ];

  /// The clock. It only notifies while a countdown runs: otherwise nothing
  /// on screen changes, and an idle overlay should not repaint every second.
  void tick() {
    final live = _items.any((i) => i.time?.state(now) == TimeState.running);
    _refresh();
    if (live) notifyListeners();
  }

  void _refresh() {
    now = DateTime.now();
    _apply(now);
  }

  void _changed() {
    _refresh();
    notifyListeners();
    onSave?.call(this);
  }

  /// A new empty item at the top, so the minimal window shows it.
  InfoItem create() {
    final item = InfoItem(id: _newId(), text: '');
    _items.insert(0, item);
    _changed();
    return item;
  }

  /// A new item after the others, leaving the strip as it is.
  InfoItem add(
    String text, {
    String icon = 'notes',
    Map<String, Object?>? extra,
  }) {
    final item = InfoItem(id: _newId(), text: text, icon: icon, extra: extra);
    _items.add(item);
    _changed();
    return item;
  }

  /// Applies the plugin's content and metadata as one saved change.
  void updatePluginItem(
    InfoItem item,
    String text,
    String icon,
    Map<String, Object?> extra, {
    required bool sunk,
  }) {
    if (item.text == text &&
        item.icon == icon &&
        item.image == null &&
        item.sunk == sunk &&
        mapEquals(item.extra, extra)) {
      return;
    }
    item.text = text;
    item.icon = icon;
    item.image = null;
    item.sunk = sunk;
    item.extra
      ..clear()
      ..addAll(extra);
    _changed();
  }

  /// The clock can repeat within a burst of API calls, so a taken id moves on.
  String _newId() {
    var stamp = DateTime.now().microsecondsSinceEpoch;
    while (byId(stamp.toRadixString(36)) != null) {
      stamp++;
    }
    return stamp.toRadixString(36);
  }

  void remove(InfoItem item) {
    if (_items.remove(item)) _changed();
  }

  /// Moves [item] to the top so the minimal window shows it.
  void pin(InfoItem item) {
    if (item.sunk) item.sunk = false;
    if (_items.remove(item)) _items.insert(0, item);
    _changed();
  }

  /// Turns the floating items round by one: forward sends the pinned item
  /// to the end, [back] pins the last one.
  void rotate({bool back = false}) {
    final v = visible;
    if (v.length < 2) return;
    if (back) return pin(v.last);
    _items.remove(v.first);
    _items.insert(_items.indexOf(v.last) + 1, v.first);
    _changed();
  }

  void setText(InfoItem item, String text) {
    item.text = text;
    _changed();
  }

  /// An edit ended with no text. An item that had text before the edit
  /// ([before]) gets it back; one that never had any is dropped, unless it
  /// carries an image or a time, which would go with it.
  void settleEmptyText(InfoItem item, String before) {
    if (before.trim().isNotEmpty) return setText(item, before);
    if (item.image == null && item.time == null) remove(item);
  }

  /// Pasted text goes on the end of the item's text.
  void appendText(InfoItem item, String text) {
    final add = text.trim();
    if (add.isEmpty) return;
    final base = item.text.trimRight();
    item.text = base.isEmpty ? add : '$base $add';
    _changed();
  }

  void setIcon(InfoItem item, String icon) {
    item.icon = icon;
    item.image = null;
    _changed();
  }

  void setImage(InfoItem item, Uint8List? png) {
    item.image = png;
    _changed();
  }

  void setSunk(InfoItem item, bool sunk) {
    item.sunk = sunk;
    _changed();
  }

  void setDetail(InfoItem item, bool detail) {
    item.detail = detail;
    _changed();
  }

  /// Adds a time tag, or re-adjusts the existing one.
  void setTime(InfoItem item, Duration remaining, TimeKind kind) {
    final now = DateTime.now();
    final tag = item.time;
    if (tag == null) {
      item.time = TimeTag(kind: kind, remaining: remaining, now: now);
    } else {
      tag.kind = kind;
      tag.set(remaining, now);
    }
    _changed();
  }

  void clearTime(InfoItem item) {
    item.time = null;
    _changed();
  }

  void toggleTime(InfoItem item) {
    if (item.sunk) return;
    item.time?.toggle(DateTime.now());
    _changed();
  }

  void _apply(DateTime now) {
    final top = pinned;
    for (final item in _items) {
      final t = item.time;
      if (t == null) continue;
      if (item.sunk) {
        t.pause(now);
      } else if (t.kind == TimeKind.timer && !t.manual) {
        item == top ? t.start(now) : t.pause(now);
      }
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }
}
