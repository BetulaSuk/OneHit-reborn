import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/item/info_item_view.dart';
import 'package:onehit/item/item_store.dart';
import 'package:onehit/mini_window/mini_window.dart';
import 'package:onehit/plugin.dart';
import 'package:onehit/shell/shell_actions.dart';
import 'package:onehit/strings.dart';
import 'package:onehit/theme/tokens.dart';

import 'plugin_ui_test.dart' show loadFonts, registerLogos;

class _Actions implements ShellActions {
  @override
  void moveBy(Offset delta) {}
  @override
  void moveDone() {}
  @override
  void openList() {}
  @override
  void openMini() {}
  @override
  void select(InfoItem item) {}
  @override
  void tagDragStart(InfoItem item, Rect row, Offset pointer) {}
  @override
  void openTimeDial(InfoItem item) {}
  @override
  void holdFull() {}
  @override
  void releaseFull() {}
}

/// Renders the strip with eight agent alerts (six rows and the queue mark)
/// to PNGs for a look. Off unless ONEHIT_SHOTS names a folder.
void main() {
  final shots = Platform.environment['ONEHIT_SHOTS'];
  group('alert queue shots', skip: shots == null, () {
    setUpAll(loadFonts);

    List<InfoItem> alerts(bool zh) {
      String phrase(PluginTone tone) => switch (tone) {
        PluginTone.attention => zh ? '等待你的输入' : 'waiting for you',
        PluginTone.stopped => zh ? '出错' : 'failed',
        PluginTone.done => zh ? '已完成' : 'done',
      };
      const rows = [
        ('claude', 'Claude Code', 'OneHit-reborn', PluginTone.attention),
        ('codex', 'Codex', 'api-server', PluginTone.stopped),
        ('t3', 'T3 Code', 'site', PluginTone.attention),
        ('pi', 'pi', 'notes', PluginTone.done),
        ('herdr', 'herdr', 'build', PluginTone.stopped),
        ('claude', 'Claude Code', 'docs', PluginTone.done),
        ('codex', 'Codex', 'cli', PluginTone.attention),
        ('pi', 'pi', 'scratch', PluginTone.done),
      ];
      return [
        for (final (k, (name, label, project, tone)) in rows.indexed)
          InfoItem(
            id: 'a$k',
            text: '$label · $project — ${phrase(tone)}\nbody',
            icon: 'agents.$name',
            extra: {
              PluginExtra.plugin: 'agents',
              PluginExtra.key: '$name:$k',
              PluginExtra.tone: tone.name,
              PluginExtra.alert: true,
            },
          ),
      ];
    }

    Future<ItemStore> pump(
      WidgetTester tester, {
      required String language,
      bool large = false,
    }) async {
      strings = Strings.of(language);
      if (large) {
        OH.scale = 1.5;
        OH.userSize = 20;
      }
      addTearDown(() {
        OH.scale = 1;
        OH.userSize = OH.bodySize;
      });
      await registerLogos(tester);
      final zh = language == 'zh';
      final store = ItemStore([
        InfoItem(id: 'p', text: zh ? '写发布说明' : 'Write the release notes'),
        ...alerts(zh),
      ]);
      final block =
          6 * OH.rowPitch + OH.unit * 6 * OH.scale + OH.rowGap + OH.stripHeight;
      final size = Size(OH.stripWidth + 48, block + 48);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          // As the app sets it, so the tooltip reads in the app's face.
          theme: ThemeData(
            fontFamily: OH.face,
            fontFamilyFallback: OH.faceFallback,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(OH.scale)),
            child: RepaintBoundary(
              key: const ValueKey('shot'),
              child: ColoredBox(color: const Color(0xFFD9DAE0), child: child),
            ),
          ),
          home: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                Positioned.fill(
                  child: MiniWindow(
                    store: store,
                    anchor: Offset(24, size.height - 24 - OH.stripHeight),
                    actions: _Actions(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return store;
    }

    Future<void> shoot(WidgetTester tester, String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }

    Future<void> finish(WidgetTester tester, ItemStore store) async {
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    }

    for (final language in ['zh', 'en']) {
      for (final large in [false, true]) {
        testWidgets('queue $language ${large ? 'largest' : 'default'}', (
          tester,
        ) async {
          final store = await pump(tester, language: language, large: large);
          await tester.pumpAndSettle();
          await shoot(
            tester,
            'alert-queue-$language${large ? '-large' : ''}',
          );
          await finish(tester, store);
        });
      }

      testWidgets('sink disc hovered $language', (tester) async {
        final store = await pump(tester, language: language);
        await tester.pumpAndSettle();
        final disc = find.byWidgetPredicate(
          (w) => w is SinkDisc && w.item.id == 'a2',
        );
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(disc));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pumpAndSettle();
        await shoot(tester, 'alert-sink-hover-$language');
        await finish(tester, store);
      });
    }
  });
}
