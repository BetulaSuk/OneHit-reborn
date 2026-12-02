import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/config.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/item/info_item_view.dart';
import 'package:onehit/item/item_cards.dart';
import 'package:onehit/item/item_store.dart';
import 'package:onehit/plugin.dart';
import 'package:onehit/settings/plugin_section.dart';
import 'package:onehit/settings/settings_panel.dart';
import 'package:onehit/shell/native.dart';
import 'package:onehit/strings.dart';
import 'package:onehit/theme/tokens.dart';

/// Records every call; values live in maps like the real manager's config.
class FakePluginManager extends ChangeNotifier implements PluginManager {
  FakePluginManager(this.plugins, {Set<String> enabled = const {}})
    : _enabled = {...enabled};

  @override
  final List<OneHitPlugin> plugins;
  final Set<String> _enabled;
  final Map<String, bool> _switches = {};
  final List<String> calls = [];

  @override
  bool isEnabled(String id) => _enabled.contains(id);

  @override
  void setEnabled(String id, bool on) {
    calls.add('enable $id $on');
    on ? _enabled.add(id) : _enabled.remove(id);
    notifyListeners();
  }

  @override
  bool switchValue(String pluginId, String key) =>
      _switches['$pluginId.$key'] ??
      plugins
          .firstWhere((p) => p.id == pluginId)
          .switches
          .firstWhere((s) => s.key == key)
          .defaultValue;

  @override
  void setSwitch(String pluginId, String key, bool value) {
    calls.add('switch $pluginId.$key $value');
    _switches['$pluginId.$key'] = value;
    notifyListeners();
  }
}

class _FakePlugin extends OneHitPlugin {
  _FakePlugin(this.id, this._name, this._description, this.switches);

  @override
  final String id;
  final (String, String) _name;
  final (String, String) _description;

  @override
  final List<PluginSwitch> switches;

  @override
  String get name => strings.pick(_name.$1, _name.$2);

  @override
  String get description => strings.pick(_description.$1, _description.$2);
}

final sourceNote = ValueNotifier<String?>('Connected');

List<OneHitPlugin> fakePlugins() => [
  _FakePlugin(
    'agents',
    ('编程助手', 'Coding agents'),
    ('会话需要你时显示一条信息', 'Shows an item while a session needs you'),
    [
      PluginSwitch(key: 'claude', label: () => 'Claude Code', note: sourceNote),
      PluginSwitch(
        key: 'done',
        label: () => strings.pick('完成时提醒', 'Remind me when done'),
        defaultValue: false,
      ),
    ],
  ),
  _FakePlugin(
    'quiet',
    ('安静插件', 'Quiet plugin'),
    ('没有开关', 'Has no switches'),
    const [],
  ),
];

InfoItem toned(PluginTone? tone, String text, {TimeTag? time}) => InfoItem(
  id: '${tone?.name}$text',
  text: text,
  icon: 'code',
  time: time,
  extra: {if (tone != null) PluginExtra.tone: tone.name},
);

/// A store that stops its clock when the test ends.
ItemStore storeFor(List<InfoItem> items) {
  final store = ItemStore(items);
  _stores.add(store);
  return store;
}

final _stores = <ItemStore>[];

/// Unmounts the tree and stops the stores' clocks, which the test binding
/// checks for before any tear-down runs.
Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (final s in _stores) {
    s.dispose();
  }
  _stores.clear();
}

Widget panel(WidgetTester tester, {PluginManager? plugins}) {
  tester.view.physicalSize = const Size(800, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Material(
      color: const Color(0xFFD9DAE0),
      child: Center(
        child: SizedBox(
          height: 2000,
          child: SettingsPanel(
            config: ConfigStore(const OneHitConfig(), onSave: (_) {}),
            native: NativeBridge(),
            store: storeFor([InfoItem(id: 'a', text: 'a')]),
            prefixFree: true,
            onRecordPrefix: (_) {},
            onClose: () {},
            plugins: plugins,
          ),
        ),
      ),
    ),
  );
}

Color groundOf(WidgetTester tester, InfoItem item) {
  final box = tester.widget<Container>(
    find
        .descendant(
          of: find.byWidgetPredicate(
            (w) => w is InfoItemView && w.item == item,
          ),
          matching: find.byType(Container),
        )
        .first,
  );
  return ((box.decoration as ShapeDecoration).color!).withValues(alpha: 1);
}

void main() {
  setUp(() => sourceNote.value = 'Connected');
  tearDown(() => strings = Strings.of(''));

  group('plugin section', () {
    testWidgets('is hidden without plugins', (tester) async {
      strings = Strings.of('en');
      await tester.pumpWidget(panel(tester));
      expect(find.text('Plugins'), findsNothing);

      await tester.pumpWidget(
        panel(tester, plugins: FakePluginManager(const [])),
      );
      expect(find.text('Plugins'), findsNothing);
      expect(find.byType(SwitchRow), findsNothing);
      await finish(tester);
    });

    testWidgets('turns a plugin and its switches on and off', (tester) async {
      strings = Strings.of('en');
      final m = FakePluginManager(fakePlugins());
      await tester.pumpWidget(panel(tester, plugins: m));
      expect(find.text('Plugins'), findsOneWidget);
      expect(find.text('Coding agents'), findsOneWidget);
      expect(find.text('Has no switches'), findsOneWidget);
      // Off: its switches stay out of sight.
      expect(find.text('Claude Code'), findsNothing);

      await tester.ensureVisible(find.text('Coding agents'));
      await tester.tap(find.text('Coding agents'));
      await tester.pumpAndSettle();
      expect(m.calls, ['enable agents true']);
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);

      await tester.tap(find.text('Remind me when done'));
      await tester.pumpAndSettle();
      expect(m.calls.last, 'switch agents.done true');
      expect(m.switchValue('agents', 'done'), isTrue);

      await tester.tap(find.text('Coding agents'));
      await tester.pumpAndSettle();
      expect(m.calls.last, 'enable agents false');
      expect(find.text('Claude Code'), findsNothing);
      await finish(tester);
    });

    testWidgets('notes update live and Narrator reads them', (tester) async {
      strings = Strings.of('en');
      final handle = tester.ensureSemantics();
      final m = FakePluginManager(fakePlugins(), enabled: {'agents'});
      await tester.pumpWidget(panel(tester, plugins: m));
      expect(find.text('Connected'), findsOneWidget);

      final row = find.widgetWithText(SwitchRow, 'Claude Code');
      expect(
        tester.getSemantics(row),
        matchesSemantics(
          label: 'Claude Code',
          hint: 'Connected',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );

      sourceNote.value = 'Not installed';
      await tester.pump();
      expect(find.text('Connected'), findsNothing);
      expect(find.text('Not installed'), findsOneWidget);
      expect(tester.getSemantics(row).hint, 'Not installed');

      // An empty note shows nothing.
      sourceNote.value = '';
      await tester.pump();
      expect(find.text('Not installed'), findsNothing);
      expect(tester.getSemantics(row).hint, isEmpty);
      await finish(tester);
      handle.dispose();
    });

    testWidgets('works from the keyboard', (tester) async {
      strings = Strings.of('en');
      final m = FakePluginManager(fakePlugins());
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: SizedBox(width: 400, child: PluginSection(manager: m)),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(m.calls, ['enable agents true']);

      // Next stop: the plugin's first switch.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(m.calls.last, 'switch agents.claude false');
    });
  });

  group('plugin tones', () {
    test('each tone resolves to its state colours', () {
      final attention = toneLook(PluginTone.attention)!;
      expect(attention.ground, OH.pauseTrack);
      expect(attention.ink, OH.pauseInk);

      final stopped = toneLook(PluginTone.stopped)!;
      expect(stopped.ground, OH.endRing);
      expect(stopped.ink, OH.endInk);
      expect(stopped.glyph, OH.ink);

      final done = toneLook(PluginTone.done)!;
      expect(done.ground, OH.ground);
      expect(done.ink, OH.ink);

      expect(toneLook(null), isNull);

      // Pale-Toward-Track: faded, the red pales toward its track and the
      // ink toward the red, like an ended countdown's row.
      final faded = toneLook(PluginTone.stopped, 0)!;
      expect(faded.ground, OH.endTrack);
      expect(faded.ink, OH.endRing);
      expect(toneLook(PluginTone.attention, 0.25)!.ground, OH.pauseTrack);
    });

    testWidgets('pills take the tone; a countdown wins', (tester) async {
      final now = DateTime(2026, 1, 1, 9);
      final attention = toned(PluginTone.attention, 'a');
      final stopped = toned(PluginTone.stopped, 's');
      final done = toned(PluginTone.done, 'd');
      final plain = toned(null, 'p');
      final timed = toned(
        PluginTone.stopped,
        't',
        time: TimeTag(
          kind: TimeKind.reminder,
          remaining: const Duration(minutes: 5),
          running: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              for (final item in [attention, stopped, done, plain, timed])
                InfoItemView(item: item, now: now),
            ],
          ),
        ),
      );
      expect(groundOf(tester, attention), OH.pauseTrack);
      expect(groundOf(tester, stopped), OH.endRing);
      expect(groundOf(tester, done), OH.ground);
      expect(groundOf(tester, plain), OH.ground);
      expect(groundOf(tester, timed), OH.pauseTrack);

      final text = tester.widget<Text>(find.text('s'));
      expect(text.style!.color, OH.endInk);
      expect(tester.widget<Text>(find.text('a')).style!.color, OH.pauseInk);
    });

    testWidgets('an expanded item keeps the white card; its strip the tone', (
      tester,
    ) async {
      final item = toned(PluginTone.stopped, 'stopped')..detail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: DetailCard(item: item, now: DateTime(2026), height: 80),
        ),
      );
      final card = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(DetailCard),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((card.decoration as ShapeDecoration).color, OH.ground);
      expect(groundOf(tester, item), OH.endRing);
    });
  });

  group('agent logos', () {
    tearDown(() {
      pluginImages.clear();
      pluginIcons.clear();
    });

    InfoItem agent(PluginTone tone, String name) => InfoItem(
      id: '$name${tone.name}',
      text: name,
      icon: 'agents.$name',
      extra: {PluginExtra.plugin: 'agents', PluginExtra.tone: tone.name},
    );

    testWidgets('a plugin picture replaces the glyph, in the glyph ink', (
      tester,
    ) async {
      pluginImages['agents.claude'] = const AssetImage(
        'assets/agents/claude.png',
      );
      pluginIcons['agents.claude'] = Icons.smart_toy_rounded;
      final items = [
        for (final tone in PluginTone.values) agent(tone, 'claude'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              for (final i in items) InfoItemView(item: i, now: DateTime(2026)),
            ],
          ),
        ),
      );
      expect(find.byIcon(Icons.smart_toy_rounded), findsNothing);
      Color inkOf(InfoItem i) => tester
          .widget<Image>(
            find.descendant(
              of: find.byWidgetPredicate(
                (w) => w is InfoItemView && w.item == i,
              ),
              matching: find.byType(Image),
            ),
          )
          .color!;
      // Each tone's glyph ink: amber while waiting, ink otherwise.
      expect(inkOf(items[0]), OH.pauseInk);
      expect(inkOf(items[1]), OH.ink);
      expect(inkOf(items[2]), OH.ink);
      final image = tester.widget<Image>(find.byType(Image).first);
      expect(image.colorBlendMode, BlendMode.srcIn);
    });

    testWidgets('the glyph comes back when the picture fails', (tester) async {
      final broken = MemoryImage(Uint8List.fromList([1, 2, 3, 4]));
      pluginImages['agents.broken'] = broken;
      pluginIcons['agents.broken'] = Icons.smart_toy_rounded;
      await tester.pumpWidget(
        MaterialApp(
          home: InfoItemView(
            item: agent(PluginTone.attention, 'broken'),
            now: DateTime(2026),
          ),
        ),
      );
      await tester.runAsync(() async {
        final done = Completer<void>();
        broken
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener(
                (_, _) => done.complete(),
                onError: (_, _) => done.complete(),
              ),
            );
        await done.future;
      });
      await tester.pump();
      final glyph = tester.widget<Icon>(find.byIcon(Icons.smart_toy_rounded));
      expect(glyph.color, OH.pauseInk);
    });

    test('every declared logo file is a square PNG of at least 128 px', () {
      for (final name in ['claude', 'pi', 'herdr', 't3', 'codex']) {
        final bytes = File('assets/agents/$name.png').readAsBytesSync();
        // PNG signature, then the IHDR width and height.
        expect(bytes.sublist(1, 4), 'PNG'.codeUnits, reason: name);
        final data = ByteData.sublistView(bytes);
        final w = data.getUint32(16);
        final h = data.getUint32(20);
        expect(w, h, reason: name);
        expect(w, greaterThanOrEqualTo(128), reason: name);
        // Colour type 6: RGBA, so the ground stays transparent.
        expect(bytes[25], 6, reason: name);
      }
    });
  });

  // Renders the section and the pills to PNGs for a look. Off unless
  // ONEHIT_SHOTS names a folder.
  final shots = Platform.environment['ONEHIT_SHOTS'];
  group('shots', skip: shots == null, () {
    setUpAll(loadFonts);

    Future<void> shoot(WidgetTester tester, String name) async {
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
      });
    }

    for (final language in ['zh', 'en']) {
      for (final on in [true, false]) {
        testWidgets('settings $language ${on ? 'on' : 'off'}', (tester) async {
          strings = Strings.of(language);
          sourceNote.value = language == 'zh'
              ? 'herdr 的服务以管理员身份运行，请加上 --allow-unelevated-clients 重启它'
              : "herdr's server runs as administrator — restart it with "
                    '--allow-unelevated-clients';
          await shotSettings(tester, on: on);
          await shoot(tester, 'settings-$language-${on ? 'on' : 'off'}');
          await finish(tester);
        });
      }
    }

    for (final language in ['zh', 'en']) {
      for (final side in ['left', 'right']) {
        testWidgets('settings scrolled $language, menu $side', (tester) async {
          strings = Strings.of(language);
          await shotScreen(tester, menuLeft: side == 'left');
          await shoot(tester, 'settings-scrolled-$language-menu-$side');
          await finish(tester);
        });
      }
    }

    testWidgets('settings scrolled en largest text', (tester) async {
      strings = Strings.of('en');
      OH.scale = 1.5;
      OH.userSize = 20;
      addTearDown(() {
        OH.scale = 1;
        OH.userSize = OH.bodySize;
      });
      await shotScreen(tester, menuLeft: true);
      await shoot(tester, 'settings-scrolled-en-large');
      await finish(tester);
    });

    testWidgets('agent logos', (tester) async {
      strings = Strings.of('en');
      await registerLogos(tester);
      final now = DateTime(2026, 1, 1, 9);
      tester.view.physicalSize = const Size(1460, 1240);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      InfoItem agent(String name, String label, PluginTone tone) => InfoItem(
        id: '$name${tone.name}',
        text:
            '$label · OneHit-reborn — ${switch (tone) {
              PluginTone.attention => 'needs you',
              PluginTone.stopped => 'stopped',
              PluginTone.done => 'done',
            }}\nfix the alert rows',
        icon: 'agents.$name',
        extra: {PluginExtra.plugin: 'agents', PluginExtra.tone: tone.name},
      );
      const names = [
        ('claude', 'Claude Code'),
        ('pi', 'pi'),
        ('herdr', 'herdr'),
        ('t3', 'T3 Code'),
        ('codex', 'Codex'),
      ];
      Widget column(String title, List<Widget> rows) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: OH.itemText.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
          for (final r in rows) ...[r, SizedBox(height: OH.rowGap * 2)],
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: const ValueKey('shot'),
            child: Material(
              color: const Color(0xFFD9DAE0),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 24,
                  children: [
                    for (final tone in PluginTone.values)
                      column('strip · ${tone.name}', [
                        for (final (n, l) in names)
                          InfoItemView(item: agent(n, l, tone), now: now),
                      ]),
                    column('preview row · fade .625', [
                      for (final (n, l) in names)
                        InfoItemView(
                          item: agent(n, l, PluginTone.stopped),
                          now: now,
                          lifted: false,
                          fade: 0.625,
                        ),
                    ]),
                    column('alert row · flat', [
                      for (final (n, l) in names)
                        InfoItemView(
                          item: agent(n, l, PluginTone.attention),
                          now: now,
                          lifted: false,
                        ),
                    ]),
                    column('detail card', [
                      for (final (i, (n, l)) in names.take(3).indexed)
                        DetailCard(
                          item: agent(n, l, PluginTone.values[i])
                            ..detail = true,
                          now: now,
                          height: 60,
                        ),
                    ]),
                    column('glyph fallback', [
                      InfoItemView(
                        item: InfoItem(
                          id: 'fb',
                          text: 'Picture failed: glyph',
                          icon: 'agents.missing',
                          extra: {PluginExtra.tone: 'attention'},
                        ),
                        now: now,
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await shoot(tester, 'logos');
    });

    for (final large in [false, true]) {
      testWidgets('agent detail card ${large ? 'largest' : 'default'}', (
        tester,
      ) async {
        strings = Strings.of('en');
        if (large) {
          OH.scale = 1.5;
          OH.userSize = 20;
        }
        addTearDown(() {
          OH.scale = 1;
          OH.userSize = OH.bodySize;
        });
        await registerLogos(tester);
        tester.view.physicalSize = Size(1100 * OH.scale, 1080);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final now = DateTime(2026, 1, 1, 9);
        InfoItem card(PluginTone tone, String id) => InfoItem(
          id: id,
          text:
              'Claude Code · OneHit-reborn — needs you (approve Bash: '
              'flutter test test/plugin_ui_test.dart)\n$agentBody',
          icon: 'agents.claude',
          detail: true,
          extra: {PluginExtra.plugin: 'agents', PluginExtra.tone: tone.name},
        );
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(OH.scale)),
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: Material(
                  color: const Color(0xFFD9DAE0),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tone in PluginTone.values) ...[
                          DetailCard(
                            item: card(tone, tone.name),
                            now: now,
                            height: 160,
                            screenHeight: 1080,
                          ),
                          const SizedBox(width: 24),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        await shoot(tester, 'detail-agent-${large ? 'large' : 'default'}');
      });
    }

    testWidgets('settings en largest text', (tester) async {
      strings = Strings.of('en');
      OH.scale = 1.5;
      OH.userSize = 20;
      addTearDown(() {
        OH.scale = 1;
        OH.userSize = OH.bodySize;
      });
      sourceNote.value =
          "herdr's server runs as administrator — restart it "
          'with --allow-unelevated-clients';
      await shotSettings(tester, on: true);
      await shoot(tester, 'settings-en-large');
      await finish(tester);
    });

    testWidgets('pills', (tester) async {
      strings = Strings.of('zh');
      final now = DateTime(2026, 1, 1, 9);
      tester.view.physicalSize = const Size(1500, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget column(String title, List<Widget> rows) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: OH.itemText.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
          for (final r in rows) ...[r, SizedBox(height: OH.rowGap * 2)],
        ],
      );
      final items = [
        toned(PluginTone.attention, 'Claude Code 等你批准：运行 flutter test'),
        toned(PluginTone.stopped, 'pi 出错了：rate limit exceeded'),
        toned(PluginTone.done, 'T3 Code 完成了这一轮'),
        toned(PluginTone.attention, 'herdr needs input', time: null),
      ];
      final timed = toned(
        PluginTone.stopped,
        '倒计时优先',
        time: TimeTag(
          kind: TimeKind.reminder,
          remaining: const Duration(minutes: 25),
          now: now,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: const ValueKey('shot'),
            child: Material(
              color: const Color(0xFFD9DAE0),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Wrap(
                  spacing: 32,
                  runSpacing: 24,
                  children: [
                    column('strip (fade 1, lifted)', [
                      for (final i in items) InfoItemView(item: i, now: now),
                      InfoItemView(item: timed, now: now),
                    ]),
                    column('preview (fade .625 / .25)', [
                      for (final i in items.take(3)) ...[
                        InfoItemView(
                          item: i,
                          now: now,
                          lifted: false,
                          fade: 0.625,
                        ),
                        InfoItemView(
                          item: i,
                          now: now,
                          lifted: false,
                          fade: 0.25,
                        ),
                      ],
                    ]),
                    column('alert rows (flat) + drop ring', [
                      for (final i in items.take(3))
                        InfoItemView(item: i, now: now, lifted: false),
                      for (final i in items.take(3))
                        InfoItemView(
                          item: i,
                          now: now,
                          lifted: false,
                          ring: OH.ink,
                        ),
                    ]),
                    column('detail', [
                      for (final i in items.take(3))
                        DetailCard(
                          item: InfoItem(
                            id: '${i.id}d',
                            text: '${i.text}\n第二行：会话 3f2a · ~/OneHit-reborn',
                            icon: 'code',
                            detail: true,
                            extra: i.extra,
                          ),
                          now: now,
                          height: 60,
                        ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await shoot(tester, 'pills');
    });
  });
}

/// About 400 characters, like an agent's last message.
const agentBody =
    'OneHit-reborn · fix the alert rows\n'
    'I changed the mini window so hovering an alert row no longer opens '
    'the preview, and a click now brings the item to the front. The widget '
    'tests pass, but I want to run the full suite before I touch the '
    'settings panel. Shall I run flutter test now, or would you rather '
    'review the diff in lib/mini_window/mini_window.dart first?';

/// The agents' marks as the plugin declares them, decoded up front so a
/// shot shows them.
Future<void> registerLogos(WidgetTester tester) async {
  for (final name in ['claude', 'pi', 'herdr', 't3', 'codex']) {
    final provider = MemoryImage(
      File('assets/agents/$name.png').readAsBytesSync(),
    );
    pluginImages['agents.$name'] = provider;
    pluginIcons['agents.$name'] = Icons.smart_toy_rounded;
    await tester.runAsync(() async {
      final done = Completer<void>();
      provider
          .resolve(ImageConfiguration.empty)
          .addListener(
            ImageStreamListener(
              (_, _) => done.complete(),
              onError: (_, _) => done.complete(),
            ),
          );
      await done.future;
    });
  }
  addTearDown(() {
    pluginImages.clear();
    pluginIcons.clear();
  });
}

/// The whole screen: a strip near one edge, Settings opened beside it and
/// scrolled down a way, so the fixed header and the scroll bar show.
Future<void> shotScreen(WidgetTester tester, {required bool menuLeft}) async {
  final size = Size(1440 * OH.scale.clamp(1, 1.34), 1000);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Strip at the right edge: the panel opens left of it, the menu left of
  // the panel. Strip at the left edge: panel right of it, menu on its right.
  final strip =
      Offset(
        menuLeft ? size.width - 40 - OH.stripWidth : 40,
        size.height / 2 - OH.stripHeight / 2,
      ) &
      Size(OH.stripWidth, OH.stripHeight);
  final m = FakePluginManager(fakePlugins(), enabled: {'agents'});
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(OH.scale),
        ),
        child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: Material(
            color: const Color(0xFFD9DAE0),
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: strip,
                  child: InfoItemView(
                    item: InfoItem(id: 's', text: strings.fontSample),
                    now: DateTime(2026),
                  ),
                ),
                Positioned.fill(
                  child: SettingsPanel(
                    config: ConfigStore(
                      OneHitConfig(fontSize: OH.userSize),
                      onSave: (_) {},
                    ),
                    native: NativeBridge(),
                    store: storeFor([
                      InfoItem(id: 'a', text: strings.fontSample),
                    ]),
                    prefixFree: true,
                    onRecordPrefix: (_) {},
                    onClose: () {},
                    plugins: m,
                    beside: strip,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  // Scrolled by the menu, to the Text section.
  await tester.tap(
    find.descendant(
      of: find.byType(SectionMenu),
      matching: find.text(strings.text),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> shotSettings(WidgetTester tester, {required bool on}) async {
  tester.view.physicalSize = Size(560 * OH.scale, 1700 * OH.scale);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final m = FakePluginManager(fakePlugins(), enabled: {if (on) 'agents'});
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(OH.scale)),
        child: Material(
          color: const Color(0xFFD9DAE0),
          child: Align(
            alignment: Alignment.topCenter,
            child: RepaintBoundary(
              key: const ValueKey('shot'),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SettingsPanel(
                  config: ConfigStore(
                    OneHitConfig(fontSize: OH.userSize),
                    onSave: (_) {},
                  ),
                  native: NativeBridge(),
                  store: storeFor([
                    InfoItem(id: 'a', text: strings.fontSample, icon: 'notes'),
                  ]),
                  prefixFree: true,
                  onRecordPrefix: (_) {},
                  onClose: () {},
                  plugins: m,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The real faces, so the shots read like the app.
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(
        File(f).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }

  const fonts = r'C:\Windows\Fonts';
  await load(OH.face, ['$fonts\\SegUIVar.ttf']);
  await load('Segoe UI', ['$fonts\\segoeui.ttf', '$fonts\\segoeuib.ttf']);
  await load('Microsoft YaHei UI', ['$fonts\\msyh.ttc', '$fonts\\msyhbd.ttc']);
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  await load('MaterialIcons', [
    '${artifacts.path}/material_fonts/materialicons-regular.otf',
  ]);
}
