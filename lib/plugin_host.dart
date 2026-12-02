import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'config.dart';
import 'item/info_item.dart';
import 'item/item_store.dart';
import 'plugin.dart';

class PluginHub extends ChangeNotifier implements PluginManager {
  PluginHub(
    this.store,
    this._config,
    this._supportDir,
    List<OneHitPlugin> plugins, {
    void Function(String)? onAnnounce,
  }) : plugins = List.unmodifiable(plugins),
       _announce = onAnnounce ?? _sendAnnouncement {
    _config.addListener(_sync);
    _sync();
  }

  final ItemStore store;
  final ConfigStore _config;
  final Directory _supportDir;
  final void Function(String) _announce;
  final _hosts = <String, _Host>{};
  Map<String, Map<String, Object?>>? _previous;

  @override
  final List<OneHitPlugin> plugins;

  Map<String, Object?> _settings(String id) => _config.value.plugins[id] ?? {};

  void _save(String id, Map<String, Object?> settings) => _config.update(
    _config.value.copyWith(
      plugins: {
        ..._config.value.plugins,
        id: {...settings},
      },
    ),
  );

  @override
  bool isEnabled(String id) => _settings(id)['enabled'] == true;

  @override
  void setEnabled(String id, bool on) {
    if (isEnabled(id) != on && plugins.any((p) => p.id == id)) {
      _save(id, {..._settings(id), 'enabled': on});
    }
  }

  @override
  bool switchValue(String pluginId, String key) {
    final saved = _settings(pluginId)[key];
    if (saved is bool) return saved;
    for (final plugin in plugins) {
      if (plugin.id != pluginId) continue;
      for (final setting in plugin.switches) {
        if (setting.key == key) return setting.defaultValue;
      }
    }
    return false;
  }

  @override
  void setSwitch(String pluginId, String key, bool value) {
    if (plugins.any(
          (p) => p.id == pluginId && p.switches.any((s) => s.key == key),
        ) &&
        switchValue(pluginId, key) != value) {
      _save(pluginId, {..._settings(pluginId), key: value});
    }
  }

  void _sync() {
    final settings = _config.value.plugins;
    if (identical(settings, _previous)) return;
    _previous = settings;
    for (final plugin in plugins) {
      final id = plugin.id;
      if (isEnabled(id)) {
        if (_hosts.containsKey(id)) continue;
        pluginIcons.addAll(plugin.icons);
        pluginImages.addAll(plugin.images);
        final host = _Host(this, plugin);
        _hosts[id] = host;
        plugin.attach(host);
      } else {
        final host = _hosts.remove(id);
        if (host != null) {
          host.close();
        } else {
          // A crash can leave saved items even for a now-disabled plugin.
          for (final item in store.all) {
            if (item.extra[PluginExtra.plugin] == id) store.remove(item);
          }
        }
      }
    }
    notifyListeners();
  }

  static void _sendAnnouncement(String text) {
    final view = PlatformDispatcher.instance.implicitView;
    if (view != null) {
      unawaited(
        SemanticsService.sendAnnouncement(view, text, TextDirection.ltr),
      );
    }
  }

  @override
  void dispose() {
    _config.removeListener(_sync);
    for (final host in _hosts.values) {
      host.close();
    }
    _hosts.clear();
    super.dispose();
  }
}

class _Host implements PluginHost {
  _Host(this.hub, this.plugin) {
    for (final item in store.all) {
      if (item.extra[PluginExtra.plugin] != plugin.id) continue;
      final key = item.extra[PluginExtra.key];
      if (key is String && !_items.containsKey(key)) {
        _items[key] = item;
      } else {
        store.remove(item);
      }
    }
    store.addListener(_detectDeletes);
  }

  final PluginHub hub;
  final OneHitPlugin plugin;
  final _items = <String, InfoItem>{};
  final _dismissed = <String, String>{};
  bool _active = true;

  @override
  ItemStore get store => hub.store;

  @override
  Map<String, Object?> get settings => {...hub._settings(plugin.id)};

  @override
  void saveSettings(Map<String, Object?> settings) {
    if (_active) hub._save(plugin.id, {...settings, 'enabled': true});
  }

  @override
  Directory get dataDir => Directory.fromUri(
    hub._supportDir.uri.resolve('plugins/${Uri.encodeComponent(plugin.id)}'),
  )..createSync(recursive: true);

  void _detectDeletes() {
    _items.removeWhere((key, item) {
      if (store.byId(item.id) != null) return false;
      final sig = item.extra[PluginExtra.sig];
      if (sig is String) _dismissed[key] = sig;
      return true;
    });
  }

  @override
  void show(List<PluginNotice> notices) {
    if (!_active) return;
    final desired = {for (final notice in notices) notice.key: notice};
    for (final key in _items.keys.toList()) {
      if (!desired.containsKey(key)) store.remove(_items.remove(key)!);
    }
    for (final notice in desired.values) {
      if (_dismissed[notice.key] == notice.sig) continue;
      _dismissed.remove(notice.key);
      final item = _items[notice.key];
      final extra = <String, Object?>{
        ...?item?.extra,
        PluginExtra.plugin: plugin.id,
        PluginExtra.key: notice.key,
        PluginExtra.tone: notice.tone.name,
        PluginExtra.alert: notice.alert,
        PluginExtra.sig: notice.sig,
      };
      final text = notice.body == null
          ? notice.text
          : '${notice.text}\n${notice.body}';
      if (item == null) {
        final added = _items[notice.key] = store.add(
          text,
          icon: notice.icon,
          extra: extra,
        );
        if (notice.expand) store.setDetail(added, true);
        if (notice.alert) announce(notice.text);
      } else {
        // A new state is news: a sunk item floats back, and either way
        // Narrator hears it.
        final changed = item.extra[PluginExtra.sig] != notice.sig;
        store.updatePluginItem(
          item,
          text,
          notice.icon,
          extra,
          sunk: item.sunk && !changed,
        );
        if (changed && notice.alert) announce(notice.text);
      }
    }
  }

  @override
  void announce(String text) {
    if (_active) hub._announce(text);
  }

  void close() {
    _active = false;
    store.removeListener(_detectDeletes);
    plugin.detach();
    for (final item in store.all) {
      if (item.extra[PluginExtra.plugin] == plugin.id) store.remove(item);
    }
    for (final key in plugin.icons.keys) {
      pluginIcons.remove(key);
    }
    for (final key in plugin.images.keys) {
      pluginImages.remove(key);
    }
  }
}
