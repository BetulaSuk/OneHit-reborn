import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import 'api/api_server.dart';
import 'config.dart';
import 'item/item_store.dart';
import 'item/storage.dart';
import 'plugin.dart';
import 'plugin_host.dart';
import 'plugins/agents/agents_plugin.dart';
import 'shell/native.dart';
import 'shell/shell.dart';
import 'theme/tokens.dart';

/// Custom plugins go here; each can add tag zones and watch the store.
final _agents = AgentsPlugin();
final List<OneHitPlugin> plugins = [_agents];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  final storage = Storage(await getApplicationSupportDirectory());
  final config = ConfigStore(
    await OneHitConfig.load(storage.config),
    onSave: storage.saveConfig,
  );
  applyConfig(config.value);
  final store = ItemStore(await storage.loadItems(), onSave: storage.saveItems);
  final hub = PluginHub(store, config, storage.dir, plugins);
  hub.addListener(_agents.syncSettings);
  var pluginsClosed = false;
  AppLifecycleListener(
    onExitRequested: () async {
      if (!pluginsClosed) {
        pluginsClosed = true;
        hub.dispose();
        await storage.flush(store);
      }
      return AppExitResponse.exit;
    },
  );

  final api = ApiServer(store, storage.apiInfo);
  void syncApi() => api.setEnabled(config.value.apiEnabled);
  config.addListener(syncApi);
  syncApi();

  // The window covers the chosen display's work area (not the whole
  // monitor, so Windows never treats it as a fullscreen app). Only the
  // drawn parts take the mouse; see shell/regions.dart.
  final native = NativeBridge();
  final work =
      (await native.placeOn(config.value.display))?.$2 ?? const Size(1280, 720);

  final saved = await storage.loadAnchor();
  final fallback = Offset(
    work.width - OH.stripWidth - 40,
    40 + 2 * OH.rowPitch,
  );
  final anchor =
      saved == null ||
          saved.dx < 0 ||
          saved.dy < 0 ||
          saved.dx > work.width - OH.stripWidth ||
          saved.dy > work.height - OH.stripHeight
      ? fallback
      : saved;

  const options = WindowOptions(
    titleBarStyle: TitleBarStyle.hidden,
    backgroundColor: Colors.transparent,
    skipTaskbar: true,
    alwaysOnTop: true,
    title: 'OneHit',
  );
  windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setAsFrameless();
    await windowManager.setHasShadow(false);
    await windowManager.setBackgroundColor(Colors.transparent);
    // Dropping the frame can shift the bounds, so place it again.
    await native.placeOn(config.value.display);
    await windowManager.show();
    _settle();
  });

  runApp(
    OneHitApp(
      child: OneHitShell(
        store: store,
        config: config,
        storage: storage,
        native: native,
        zones: [...builtInZones(), for (final p in plugins) ...p.zones],
        plugins: hub,
        anchor: anchor,
      ),
    ),
  );
}

class OneHitApp extends StatelessWidget {
  const OneHitApp({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: ThemeData(
        canvasColor: Colors.transparent,
        scaffoldBackgroundColor: Colors.transparent,
        fontFamily: OH.face,
        fontFamilyFallback: OH.faceFallback,
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: OH.ink,
          selectionColor: Color(0x33111114),
        ),
      ),
      builder: (context, child) => _TextSize(child: child!),
      home: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// Reads the Windows text size into [OH.scale]. Geometry reads that value
/// while it builds, so a change rebuilds the whole tree once.
class _TextSize extends StatelessWidget {
  const _TextSize({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scale =
        MediaQuery.textScalerOf(context).scale(OH.bodySize) / OH.bodySize;
    if (scale != OH.scale) {
      OH.scale = scale;
      // The first build sets it before anything below reads it.
      if (_built) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _rebuildAll(context as Element),
        );
      }
    }
    _built = true;
    return child;
  }

  static bool _built = false;

  static void _rebuildAll(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_rebuildAll);
  }
}

/// The engine collects garbage in the idle time after a frame, and an idle
/// strip draws no frames. A short run of empty frames once startup is done
/// lets it drop the ~250MB that loading leaves committed.
void _settle() {
  var left = 20;
  Timer.periodic(const Duration(milliseconds: 250), (timer) {
    SchedulerBinding.instance.scheduleFrame();
    if (--left == 0) timer.cancel();
  });
}
