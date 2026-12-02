import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/config.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/item/item_store.dart';
import 'package:onehit/settings/settings_panel.dart';
import 'package:onehit/shell/native.dart';
import 'package:onehit/strings.dart';
import 'package:onehit/theme/controls.dart';
import 'package:onehit/theme/tokens.dart';

import 'plugin_ui_test.dart' show FakePluginManager, fakePlugins, loadFonts;

const screen = Size(1400, 900);

/// A strip near the left edge: the panel opens to its right.
final leftStrip = const Offset(40, 420) & Size(OH.stripWidth, OH.stripHeight);

/// A strip near the right edge: the panel opens to its left.
final rightStrip =
    Offset(screen.width - 40 - OH.stripWidth, 420) &
    Size(OH.stripWidth, OH.stripHeight);

late ItemStore _store;

Future<void> pumpSettings(
  WidgetTester tester, {
  required Rect beside,
  Size size = screen,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _store = ItemStore([InfoItem(id: 'a', text: 'a')]);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(OH.scale),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: SettingsPanel(
                  config: ConfigStore(
                    OneHitConfig(fontSize: OH.userSize),
                    onSave: (_) {},
                  ),
                  native: NativeBridge(),
                  store: _store,
                  prefixFree: true,
                  onRecordPrefix: (_) {},
                  onClose: () {},
                  plugins: FakePluginManager(fakePlugins()),
                  beside: beside,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  _store.dispose();
}

Finder menuItem(String title) =>
    find.descendant(of: find.byType(SectionMenu), matching: find.text(title));

Finder panelTitle(String title) =>
    find.descendant(of: find.byType(PanelSection), matching: find.text(title));

/// The panel's own box: the white card holding the header and sections.
Rect panelRect(WidgetTester tester) => tester.getRect(
  find
      .ancestor(of: find.text(strings.settings), matching: find.byType(Focus))
      .first,
);

/// The sections the menu marks as current.
List<String> marked(WidgetTester tester) => [
  for (final p in tester.widgetList<Pressable>(
    find.descendant(
      of: find.byType(SectionMenu),
      matching: find.byType(Pressable),
    ),
  ))
    if (p.selected == true)
      ((p.child as AnimatedContainer).child! as Text).data!,
];

void main() {
  setUp(() => strings = Strings.of('en'));
  tearDown(() => strings = Strings.of(''));

  testWidgets('the menu lists every section, Plugins included', (tester) async {
    await pumpSettings(tester, beside: leftStrip);
    for (final s in SettingsSection.values) {
      expect(menuItem(s.title), findsOneWidget, reason: s.title);
    }
    expect(marked(tester), [strings.language]);
    await finish(tester);
  });

  testWidgets('a title scrolls to its section and is marked', (tester) async {
    await pumpSettings(tester, beside: leftStrip);
    final panel = panelRect(tester);
    await tester.tap(menuItem(strings.text));
    await tester.pumpAndSettle();

    final title = tester.getRect(panelTitle(strings.text));
    // In view, at the top of the scrolling part, under the header.
    final header = tester.getRect(find.text(strings.settings));
    expect(title.top, greaterThan(header.bottom));
    expect(title.top, lessThan(header.bottom + OH.unit * 12));
    expect(marked(tester), [strings.text]);

    // The last section, which cannot reach the top, still gets the mark.
    await tester.tap(menuItem(strings.plugins));
    await tester.pumpAndSettle();
    expect(marked(tester), [strings.plugins]);
    expect(
      tester.getRect(panelTitle(strings.plugins)).bottom,
      lessThan(panel.bottom),
    );
    await finish(tester);
  });

  testWidgets('scrolling moves the mark and the header stays put', (
    tester,
  ) async {
    await pumpSettings(tester, beside: leftStrip);
    final header = tester.getRect(find.text(strings.settings));
    final language = tester.getRect(panelTitle(strings.language));
    final shortcuts = tester.getRect(panelTitle(strings.shortcuts));

    await tester.drag(
      panelTitle(strings.display),
      Offset(0, -(shortcuts.top - language.top)),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(find.text(strings.settings)), header);
    expect(
      tester.getRect(panelTitle(strings.shortcuts)).top,
      lessThan(shortcuts.top),
    );
    expect(marked(tester), [strings.shortcuts]);

    // The scroll bar shows while there is more to see.
    final bar = tester.widget<RawScrollbar>(find.byType(RawScrollbar));
    expect(bar.thumbVisibility, isTrue);
    await finish(tester);
  });

  testWidgets('the menu works from the keyboard and reads as navigation', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpSettings(tester, beside: leftStrip);
    expect(find.bySemanticsLabel(strings.sectionMenu), findsOneWidget);
    final item = tester.getSemantics(menuItem(strings.language));
    expect(item.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(item.getSemanticsData().flagsCollection.isSelected, isNotNull);

    // Tab to the menu's "Text" entry, then Enter.
    final node = Focus.of(tester.element(menuItem(strings.text)));
    for (var i = 0; i < 80 && !node.hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(node.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(marked(tester), [strings.text]);

    // Space works too.
    final display = Focus.of(tester.element(menuItem(strings.display)));
    display.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(marked(tester), [strings.display]);
    await finish(tester);
    handle.dispose();
  });

  testWidgets('the menu takes the side the strip leaves free', (tester) async {
    // Strip at the left: the panel opens to its right, so the strip holds
    // the panel's left side and the menu goes right.
    await pumpSettings(tester, beside: leftStrip);
    var panel = panelRect(tester);
    var menu = tester.getRect(find.byType(SectionMenu));
    expect(panel.left, greaterThan(leftStrip.right));
    expect(menu.left, greaterThan(panel.right));
    expect((menu.center.dy - panel.center.dy).abs(), lessThan(1));

    // Strip at the right: the panel opens to its left, with room on its
    // own left for the menu.
    await finish(tester);
    await pumpSettings(tester, beside: rightStrip);
    panel = panelRect(tester);
    menu = tester.getRect(find.byType(SectionMenu));
    expect(panel.right, lessThan(rightStrip.left));
    expect(menu.right, lessThan(panel.left));
    expect(menu.overlaps(rightStrip), isFalse);
    await finish(tester);
  });

  test('the menu prefers the left and stays on screen', () {
    const menu = Size(140, 280);
    const s = Size(1400, 900);
    // Open on both sides, clear of the strip: the left.
    final free = SettingsLayout.menuAt(
      s,
      const Rect.fromLTWH(600, 100, 400, 700),
      menu,
      const Rect.fromLTWH(600, 0, 320, 52),
    );
    expect(free.dx, 600 - BesideDelegateGap.gap - 140);
    expect(free.dy, 450 - 140);

    // The left is off screen: the right.
    final edge = SettingsLayout.menuAt(
      s,
      const Rect.fromLTWH(20, 100, 400, 700),
      menu,
      const Rect.fromLTWH(440, 400, 320, 52),
    );
    expect(edge.dx, 420 + BesideDelegateGap.gap);

    // No room either side: the roomier side, kept on screen.
    final tight = SettingsLayout.menuAt(
      const Size(500, 900),
      const Rect.fromLTWH(40, 100, 400, 700),
      menu,
      const Rect.fromLTWH(0, 0, 10, 10),
    );
    expect(tight.dx, greaterThanOrEqualTo(8));
    expect(tight.dx + menu.width, lessThanOrEqualTo(492));
  });

  // Measured with the real faces: the test font draws every glyph as a
  // full em square, far wider than Segoe UI.
  testWidgets('fits at the largest text size', (tester) async {
    await tester.runAsync(loadFonts);
    OH.scale = 1.5;
    OH.userSize = 20;
    addTearDown(() {
      OH.scale = 1;
      OH.userSize = OH.bodySize;
    });
    final strip = const Offset(40, 300) & Size(OH.stripWidth, OH.stripHeight);
    await pumpSettings(tester, beside: strip, size: const Size(1920, 1040));
    final panel = panelRect(tester);
    final menu = tester.getRect(find.byType(SectionMenu));
    expect(panel.top, greaterThanOrEqualTo(8));
    expect(panel.bottom, lessThanOrEqualTo(1032));
    expect(menu.right, lessThanOrEqualTo(1912));
    expect(tester.takeException(), isNull);
    await tester.tap(menuItem(strings.plugins));
    await tester.pumpAndSettle();
    expect(marked(tester), [strings.plugins]);
    await finish(tester);
  });
}

/// The gap [BesideDelegate] keeps between a window and what opens beside
/// it, mirrored here so the expectations read as numbers.
abstract final class BesideDelegateGap {
  static const double gap = OH.unit * 3;
}
