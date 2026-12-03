import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/item/info_item_view.dart';
import 'package:onehit/item/item_cards.dart';
import 'package:onehit/item/item_store.dart';
import 'package:onehit/mini_window/mini_window.dart';
import 'package:onehit/plugin.dart';
import 'package:onehit/shell/regions.dart';
import 'package:onehit/shell/shell_actions.dart';
import 'package:onehit/strings.dart';
import 'package:onehit/theme/tokens.dart';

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

/// An agent's item as the host stores it: headline, newline, body; alerting
/// and, as agent items now arrive, expanded.
InfoItem agentItem(String id, {bool detail = true}) => InfoItem(
  id: id,
  text: 'Claude Code · $id — stopped\nThe session ended with an error.',
  icon: 'code',
  detail: detail,
  extra: {
    PluginExtra.plugin: 'agents',
    PluginExtra.key: 'claude:$id',
    PluginExtra.tone: PluginTone.stopped.name,
    PluginExtra.alert: true,
  },
);

Finder viewOf(String id) =>
    find.byWidgetPredicate((w) => w is InfoItemView && w.item.id == id);

void main() {
  late ItemStore store;
  late InfoItem pinned;
  late InfoItem alert;

  setUp(() {
    strings = Strings.of('en');
    pinned = InfoItem(id: 'p', text: 'Pinned');
    alert = agentItem('a');
    store = ItemStore([
      pinned,
      InfoItem(id: 'b', text: 'Second'),
      alert,
      InfoItem(id: 'c', text: 'Third'),
    ]);
  });

  tearDown(() => strings = Strings.of(''));

  Future<void> pumpMini(
    WidgetTester tester, {
    Size size = const Size(800, 900),
    double at = 400,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: MiniWindow(
                  store: store,
                  anchor: Offset(200, at),
                  actions: _Actions(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  }

  testWidgets('hovering an alert row keeps it under the pointer', (
    tester,
  ) async {
    await pumpMini(tester);
    expect(store.alerts, [alert]);
    final before = tester.getRect(viewOf('a'));
    final strip = tester.getRect(viewOf('p'));
    // The alert row stacks right above the strip.
    expect(before.bottom, lessThanOrEqualTo(strip.top));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(before.center);
    await tester.pump();
    await tester.pumpAndSettle();

    // Same row, same place; no preview rows took its slot.
    expect(tester.getRect(viewOf('a')), before);
    expect(viewOf('b'), findsNothing);
    expect(viewOf('c'), findsNothing);

    // The strip still opens the preview, and stays where it is.
    await mouse.moveTo(strip.center);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(viewOf('b'), findsOneWidget);
    expect(tester.getRect(viewOf('p')), strip);
    await finish(tester);
  });

  testWidgets('clicking an alert row pins it and opens its card', (
    tester,
  ) async {
    await pumpMini(tester);
    await tester.tap(viewOf('a'));
    await tester.pumpAndSettle();
    expect(store.pinned, alert);
    expect(store.alerts, isEmpty);
    // It has the detail tag, so the strip grows into its card.
    expect(
      find.byWidgetPredicate((w) => w is DetailCard && w.item == alert),
      findsOneWidget,
    );
    await finish(tester);
  });

  for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
    testWidgets('Tab then ${key.keyLabel} pins an alert row', (tester) async {
      await pumpMini(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(store.pinned, alert);
      await finish(tester);
    });
  }

  testWidgets('Narrator reads an alert row as a button that pins it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpMini(tester);
    final row = find.ancestor(
      of: viewOf('a'),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.hint == strings.bringToFront,
      ),
    );
    final node = tester.getSemantics(row);
    expect(node.label, contains('Claude Code · a — stopped'));
    // One-line views read the headline only, never the body.
    expect(node.label, isNot(contains('The session ended')));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(store.pinned, alert);
    await finish(tester);
    handle.dispose();
  });

  testWidgets('one-line views show only the headline', (tester) async {
    final item = agentItem('h', detail: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: InfoItemView(item: item, now: DateTime(2026)),
        ),
      ),
    );
    expect(find.text('Claude Code · h — stopped'), findsOneWidget);
    expect(find.textContaining('The session ended'), findsNothing);
    // A user's own item keeps its text as typed.
    expect(oneLine(InfoItem(id: 'u', text: 'one\ntwo')), 'one\ntwo');
  });

  testWidgets('the detail card shows the headline first, then the body', (
    tester,
  ) async {
    final item = agentItem('d');
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: DetailCard(
              item: item,
              now: DateTime(2026),
              height: 160,
              screenHeight: 900,
            ),
          ),
        ),
      ),
    );
    final headline = tester.getRect(find.text('Claude Code · d — stopped'));
    final body = tester.getRect(
      find.textContaining('The session ended', findRichText: true),
    );
    expect(headline.top, lessThan(body.top));
    // The card is the plain white card; the tone stays on its strip.
    final card = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(DetailCard),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((card.decoration as ShapeDecoration).color, OH.ground);
  });

  Finder discOf(String id) =>
      find.byWidgetPredicate((w) => w is SinkDisc && w.item.id == id);

  testWidgets('clicking an alert row\'s disc sinks it, not pins it', (
    tester,
  ) async {
    await pumpMini(tester);
    await tester.tap(discOf('a'));
    await tester.pumpAndSettle();
    expect(alert.sunk, isTrue);
    expect(store.pinned, pinned);
    expect(store.alerts, isEmpty);
    expect(viewOf('a'), findsNothing);
    await finish(tester);
  });

  testWidgets('clicking past the disc still pins the row', (tester) async {
    await pumpMini(tester);
    final row = tester.getRect(viewOf('a'));
    // Just past the disc.
    final disc = tester.getRect(discOf('a'));
    await tester.tapAt(Offset(disc.right + 6, row.center.dy));
    await tester.pumpAndSettle();
    expect(store.pinned, alert);
    expect(alert.sunk, isFalse);
    await finish(tester);
  });

  testWidgets('hovering the disc shows the sink look and its tooltip', (
    tester,
  ) async {
    await pumpMini(tester);
    Finder overlay() => find.descendant(
      of: discOf('a'),
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(overlay()).opacity, 0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(discOf('a')));
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(overlay()).opacity, 1);
    expect(
      find.descendant(of: discOf('a'), matching: find.byIcon(Icons.south_rounded)),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text(strings.sink), findsOneWidget);
    // Off the disc, onto the row's text: the disc settles back.
    await mouse.moveTo(tester.getRect(viewOf('a')).center);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(overlay()).opacity, 0);
    await finish(tester);
  });

  for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
    testWidgets('Tab, Tab then ${key.keyLabel} sinks an alert row', (
      tester,
    ) async {
      await pumpMini(tester);
      // The row first, then its disc.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Focus shows the same sink look as hover.
      final overlay = find.descendant(
        of: discOf('a'),
        matching: find.byType(AnimatedOpacity),
      );
      expect(tester.widget<AnimatedOpacity>(overlay).opacity, 1);
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(alert.sunk, isTrue);
      expect(store.pinned, pinned);
      await finish(tester);
    });
  }

  testWidgets('Narrator reads the disc as "Sink" plus the headline', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpMini(tester);
    final disc = find.bySemanticsLabel('Sink: Claude Code · a — stopped');
    expect(disc, findsOneWidget);
    final node = tester.getSemantics(disc);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    // The row keeps its own label, without the disc's.
    final row = tester.getSemantics(
      find.ancestor(
        of: viewOf('a'),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.hint == strings.bringToFront,
        ),
      ),
    );
    expect(row.label, isNot(contains('Sink')));
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(alert.sunk, isTrue);
    await finish(tester);
    handle.dispose();
  });

  group('at most six alert rows', () {
    late List<InfoItem> agents;

    void fill(int n) {
      agents = [for (var k = 0; k < n; k++) agentItem('q$k', detail: false)];
      store.dispose();
      store = ItemStore([pinned, ...agents]);
    }

    Finder mark() => find.byType(QueueMark);
    List<String> drawn() => [
      for (final a in agents)
        if (a != store.pinned && viewOf(a.id).evaluate().isNotEmpty) a.id,
    ];

    for (final n in [7, 9]) {
      testWidgets('$n alerts show six rows and +${n - 6}', (tester) async {
        fill(n);
        await pumpMini(tester);
        expect(store.alerts, hasLength(n), reason: 'the store keeps them all');
        expect(drawn(), [for (var k = 0; k < 6; k++) 'q$k']);
        expect(mark(), findsOneWidget);
        expect(find.text('+${n - 6}'), findsOneWidget);
        // The mark sits past the last row, at the stack's far end.
        final top = tester.getRect(viewOf('q0'));
        expect(tester.getRect(mark()).bottom, lessThanOrEqualTo(top.top));
        await finish(tester);
      });
    }

    testWidgets('a row leaving lets the next one in; the mark goes at six', (
      tester,
    ) async {
      fill(8);
      await pumpMini(tester);
      expect(find.text('+2'), findsOneWidget);

      // Sunk from its disc.
      await tester.tap(discOf('q2'));
      await tester.pumpAndSettle();
      expect(drawn(), ['q0', 'q1', 'q3', 'q4', 'q5', 'q6']);
      expect(find.text('+1'), findsOneWidget);

      // Pinned from its row.
      await tester.tap(viewOf('q0'));
      await tester.pumpAndSettle();
      expect(store.pinned, agents[0]);
      expect(drawn(), ['q1', 'q3', 'q4', 'q5', 'q6', 'q7']);
      expect(mark(), findsNothing);

      // Deleted.
      store.remove(agents[1]);
      await tester.pumpAndSettle();
      expect(drawn(), ['q3', 'q4', 'q5', 'q6', 'q7']);
      expect(mark(), findsNothing);
      await finish(tester);
    });

    testWidgets('six alerts show no mark', (tester) async {
      fill(6);
      await pumpMini(tester);
      expect(drawn(), hasLength(6));
      expect(mark(), findsNothing);
      await finish(tester);
    });

    testWidgets('a queued item changing state only moves the count', (
      tester,
    ) async {
      fill(8);
      await pumpMini(tester);
      final q7 = agents[7];
      // Its agent resolves it: no longer an alert.
      store.updatePluginItem(q7, q7.text, q7.icon, {
        ...q7.extra,
        PluginExtra.alert: false,
        PluginExtra.tone: PluginTone.done.name,
      }, sunk: true);
      await tester.pumpAndSettle();
      expect(find.text('+1'), findsOneWidget);
      // It alerts again: back in the queue, still not drawn.
      store.updatePluginItem(q7, q7.text, q7.icon, {
        ...q7.extra,
        PluginExtra.alert: true,
        PluginExtra.tone: PluginTone.attention.name,
      }, sunk: false);
      await tester.pumpAndSettle();
      expect(find.text('+2'), findsOneWidget);
      expect(viewOf('q7'), findsNothing);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    for (final large in [false, true]) {
      testWidgets(
        'the window holds six rows and the mark, '
        '${large ? 'largest' : 'default'} text',
        (tester) async {
          if (large) {
            OH.scale = 1.5;
            OH.userSize = 20;
            tester.platformDispatcher.textScaleFactorTestValue = 1.5;
          }
          addTearDown(() {
            OH.scale = 1;
            OH.userSize = OH.bodySize;
            tester.platformDispatcher.clearTextScaleFactorTestValue();
          });
          fill(8);
          await pumpMini(tester, size: const Size(800, 1400), at: 800);
          final region = tester.getRect(find.byType(HitRegion));
          final parts = [
            for (var k = 0; k < 6; k++) tester.getRect(viewOf('q$k')),
            tester.getRect(mark()),
            tester.getRect(viewOf('p')),
          ];
          for (final r in parts) {
            expect(region.contains(r.topLeft), isTrue, reason: '$r');
            expect(region.contains(r.bottomRight - const Offset(1, 1)), isTrue);
          }
          expect(
            region.height,
            6 * OH.rowPitch + QueueMark.slot + OH.stripHeight,
          );
          expect(tester.takeException(), isNull);
          await finish(tester);
        },
      );
    }

    test('near a screen edge, the stack keeps to the room there is', () {
      final pitch = OH.rowPitch;
      final slot = QueueMark.slot;
      // Room above for everything.
      expect(MiniWindow.alertPlan(8, 6 * pitch + slot, 0), (
        shown: 6,
        below: false,
      ));
      // Not above, but below.
      expect(MiniWindow.alertPlan(8, 100, 6 * pitch + slot), (
        shown: 6,
        below: true,
      ));
      // Neither: the roomier side, the rest counted in the mark.
      expect(MiniWindow.alertPlan(8, 3 * pitch + slot, 100), (
        shown: 3,
        below: false,
      ));
      expect(MiniWindow.alertPlan(4, 2 * pitch + slot, 0), (
        shown: 2,
        below: false,
      ));
      // Six alerts need no mark.
      expect(MiniWindow.alertPlan(6, 6 * pitch, 0), (shown: 6, below: false));
    });
  });

  test('a long agent body grows the card, up to 3/4 of the screen', () {
    final item = agentItem('l')
      ..text =
          'Claude Code · OneHit-reborn — needs you (approve Bash)\n'
          '${'Ran the widget tests and found two failures in the settings '
                  'panel; I would like to run flutter test again. ' * 4}';
    const scaler = TextScaler.noScaling;
    final grown = DetailCard.extraFor(item, 160, 1000, scaler);
    expect(grown, greaterThan(160));
    expect(grown, lessThanOrEqualTo(750 - OH.stripHeight));
    // Short screens cap it; the text then scrolls.
    expect(DetailCard.extraFor(item, 160, 250, scaler), 160);
    // Other items keep the configured height.
    expect(
      DetailCard.extraFor(InfoItem(id: 'x', text: 'x'), 160, 1000, scaler),
      160,
    );
  });
}
