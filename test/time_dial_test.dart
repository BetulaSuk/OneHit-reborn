import 'dart:ui' show SemanticsActionEvent, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onehit/item/info_item.dart';
import 'package:onehit/strings.dart';
import 'package:onehit/tags/time_dial.dart';

Future<void> _openDial(
  WidgetTester tester, {
  required int minutes,
  required void Function(Duration, TimeKind) onConfirm,
}) async {
  final now = DateTime.now();
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: Center(
          child: TimeDial(
            item: InfoItem(
              id: 'dial',
              text: '倒计时 🚀 مرحبًا ${List.filled(100, 'a').join()}',
              time: TimeTag(
                kind: TimeKind.timer,
                remaining: Duration(minutes: minutes),
                now: now,
              ),
            ),
            now: now,
            onConfirm: onConfirm,
            onCancel: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('zero is rejected by both keyboard and Set', (tester) async {
    final confirmed = <Duration>[];
    await _openDial(tester, minutes: 1, onConfirm: (d, _) => confirmed.add(d));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(confirmed, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(confirmed, [const Duration(minutes: 1)]);
  });

  testWidgets('hours and minutes are separate keyboard and semantic controls', (
    tester,
  ) async {
    await _openDial(tester, minutes: 59, onConfirm: (_, _) {});
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    SemanticsNode field(String label) =>
        tester.getSemantics(find.bySemanticsLabel(label));
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.arrowUp);
    expect(field(strings.hours).value, '01');
    expect(
      field(strings.hours).getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
    );
    expect(field(strings.minutes).value, '59');
    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.arrowUp);
    expect(field(strings.hours).value, '02');
    expect(field(strings.minutes).value, '00');
    final minuteField = field(strings.minutes);
    expect(
      minuteField.getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.decrease,
        viewId: tester.view.viewId,
        nodeId: minuteField.id,
      ),
    );
    await tester.pumpAndSettle();
    expect(field(strings.hours).value, '01');
    expect(field(strings.minutes).value, '59');
  });

  testWidgets(
    'a cancelled touch drag leaves no partial step in the next drag',
    (tester) async {
      await _openDial(tester, minutes: 25, onConfirm: (_, _) {});
      final digits = find.bySemanticsLabel(strings.minutes);
      String value() => tester.getSemantics(digits).value;
      final at = tester.getCenter(digits);
      final first = await tester.startGesture(
        at,
        kind: PointerDeviceKind.touch,
      );
      await first.moveBy(const Offset(0, -30));
      await first.moveBy(const Offset(0, -10));
      await first.cancel();
      await tester.pumpAndSettle();
      final before = int.parse(value());
      final second = await tester.startGesture(
        at,
        kind: PointerDeviceKind.touch,
      );
      await second.moveBy(const Offset(0, -30));
      await second.moveBy(const Offset(0, -5));
      await tester.pumpAndSettle();
      expect(int.parse(value()), before + 2);
      await second.moveBy(const Offset(0, -10));
      await second.up();
      await tester.pumpAndSettle();
      expect(int.parse(value()), before + 3);
    },
  );
}
