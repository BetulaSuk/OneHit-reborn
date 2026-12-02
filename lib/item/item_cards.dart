import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../strings.dart';
import '../theme/tokens.dart';
import 'info_item.dart';
import 'info_item_view.dart';

/// An item with the detail tag, pinned: the strip grows downward into a card
/// that shows the whole text and a larger image.
///
/// The card is always the white ground. A plugin item's tone stays on the
/// strip at its top, exactly as the collapsed item carries it, like a
/// countdown's track does on any other card (DESIGN.md, the Borrowed State
/// Rule). Below it, a plugin item shows its body, after the full headline
/// when the strip had to cut it short.
class DetailCard extends StatelessWidget {
  const DetailCard({
    super.key,
    required this.item,
    required this.now,
    required this.height,
    this.screenHeight,
    this.onTimeTap,
    this.ring,
  });

  final InfoItem item;
  final DateTime now;

  /// Extra height below the strip, from the config.
  final double height;

  /// Bounds how tall a plugin item's card grows to hold its text; see
  /// [extraFor]. Null keeps the configured [height].
  final double? screenHeight;
  final VoidCallback? onTimeTap;
  final Color? ring;

  static TextStyle get _headStyle => OH.itemText.copyWith(height: 1.45);

  static TextStyle get _bodyStyle => OH.itemText.copyWith(
    fontSize: OH.userSize - 1,
    height: 1.45,
    color: OH.inkSoft,
  );

  static double get _padTop => OH.unit * OH.scale;
  static double get _padBottom => OH.unit * 4 * OH.scale;
  static double get _imageSize => 72 * OH.scale;

  /// Width of the text below the strip, which is also the strip's own text
  /// width on an untimed item.
  static double _textWidth(InfoItem item) =>
      OH.stripWidth -
      (OH.padStart + OH.disc + OH.gap) -
      OH.padEnd -
      (item.image == null ? 0 : _imageSize + OH.gap);

  /// The headline is repeated below the strip only when the strip cut it
  /// short, or when there is no body to show instead.
  static bool _showsHeadline(InfoItem item, TextScaler scaler) {
    if (bodyOf(item.text).isEmpty) return true;
    final width =
        _textWidth(item) -
        (item.time == null ? 0 : 88 * OH.scale); // room the time cell takes
    final painter = TextPainter(
      text: TextSpan(text: headlineOf(item.text), style: OH.itemText),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final cut = painter.didExceedMaxLines;
    painter.dispose();
    return cut;
  }

  /// Extra height below the strip, scaled. Other items take the configured
  /// [configured] height. A plugin item (an agent's message, which arrives
  /// expanded) grows to hold its text: at least the setting's 60 px floor,
  /// at most the larger of [configured] and three quarters of
  /// [screenHeight] less the strip, past
  /// which its text scrolls.
  static double extraFor(
    InfoItem item,
    double configured,
    double? screenHeight,
    TextScaler scaler,
  ) {
    final set = configured * OH.scale;
    if (!isPluginItem(item) || screenHeight == null) return set;
    final painter = TextPainter(
      text: _pluginText(item, _showsHeadline(item, scaler)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: _textWidth(item));
    final text = painter.height;
    painter.dispose();
    final image = item.image == null ? 0.0 : _imageSize;
    final need = _padTop + (text > image ? text : image) + _padBottom;
    final least = 60 * OH.scale;
    final most = math.max(
      least,
      math.max(set, screenHeight * 3 / 4 - OH.stripHeight),
    );
    return need.clamp(least, most);
  }

  /// Headline (when [withHeadline]) in ink, then the body a step quieter:
  /// one weight per line, so colour and size carry the order.
  static TextSpan _pluginText(InfoItem item, bool withHeadline) {
    final body = bodyOf(item.text);
    return TextSpan(
      children: [
        if (withHeadline)
          TextSpan(
            text: body.isEmpty
                ? headlineOf(item.text)
                : '${headlineOf(item.text)}\n',
            style: _headStyle,
          ),
        if (body.isNotEmpty) TextSpan(text: body, style: _bodyStyle),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = item.image;
    final scaler = MediaQuery.textScalerOf(context);
    final extra = extraFor(item, height, screenHeight, scaler);
    final Widget text;
    if (item.text.isEmpty) {
      text = Text(
        strings.emptyItem,
        style: _headStyle.copyWith(color: OH.inkSoft),
      );
    } else if (isPluginItem(item)) {
      text = Text.rich(_pluginText(item, _showsHeadline(item, scaler)));
    } else {
      text = Text(item.text, style: _headStyle);
    }
    return Container(
      width: OH.stripWidth,
      height: OH.stripHeight + extra,
      decoration: ShapeDecoration(
        color: OH.ground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(OH.radius)),
        ),
        shadows: OH.lift,
      ),
      foregroundDecoration: ring == null
          ? null
          : ShapeDecoration(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(OH.radius)),
                side: BorderSide(color: ring!, width: 2),
              ),
            ),
      child: Column(
        children: [
          InfoItemView(
            item: item,
            now: now,
            lifted: false,
            onTimeTap: onTimeTap,
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                OH.padStart + OH.disc + OH.gap,
                _padTop,
                // The text's own scroll view keeps the end margin, so its
                // scroll bar can sit in it.
                image == null ? 0 : OH.padEnd,
                _padBottom,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ScrollingText(
                      end: image == null ? OH.padEnd : 0,
                      child: text,
                    ),
                  ),
                  if (image != null) ...[
                    SizedBox(width: OH.gap),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        OH.unit * 3 * OH.scale,
                      ),
                      child: Image.memory(
                        image,
                        width: _imageSize,
                        height: _imageSize,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The card's text, with the scroll bar showing whenever it runs past the
/// card (as in Settings), so a long agent message never just stops.
class _ScrollingText extends StatefulWidget {
  const _ScrollingText({required this.child, required this.end});

  final Widget child;

  /// Margin after the text, which the scroll bar sits in.
  final double end;

  @override
  State<_ScrollingText> createState() => _ScrollingTextState();
}

class _ScrollingTextState extends State<_ScrollingText> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawScrollbar(
    controller: _scroll,
    thumbVisibility: true,
    interactive: true,
    thickness: OH.unit,
    radius: const Radius.circular(OH.unit / 2),
    thumbColor: OH.inkSoft.withValues(alpha: 0.5),
    crossAxisMargin: OH.unit * 1.5,
    child: SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.only(right: widget.end),
      child: widget.child,
    ),
  );
}

/// The strip opened up for typing. Enter saves, Shift+Enter starts a new
/// line, Esc cancels.
class InlineEditor extends StatelessWidget {
  const InlineEditor({
    super.key,
    required this.item,
    required this.controller,
    required this.focusNode,
    required this.onCommit,
    required this.onCancel,
  });

  static double get height => OH.stripHeight + 84 * OH.scale;

  final InfoItem item;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onCommit;
  final VoidCallback onCancel;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      onCancel();
      return KeyEventResult.handled;
    }
    if ((e.logicalKey == LogicalKeyboardKey.enter ||
            e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        !HardwareKeyboard.instance.isShiftPressed) {
      onCommit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: OH.stripWidth,
      height: height,
      padding: EdgeInsets.fromLTRB(
        OH.padStart,
        OH.padStart,
        OH.padEnd,
        OH.unit * 2 * OH.scale,
      ),
      decoration: ShapeDecoration(
        color: OH.ground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(OH.radius)),
          side: const BorderSide(color: OH.ink, width: 2),
        ),
        shadows: OH.lift,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ItemDisc(item: item),
                SizedBox(width: OH.gap),
                Expanded(
                  child: Focus(
                    onKeyEvent: _key,
                    skipTraversal: true,
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      autofocus: true,
                      maxLines: null,
                      expands: true,
                      keyboardType: TextInputType.multiline,
                      style: OH.itemText.copyWith(height: 1.45),
                      cursorColor: OH.ink,
                      cursorWidth: 1.5,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.only(top: 9 * OH.scale),
                        hintText: strings.writeSomething,
                        hintStyle: const TextStyle(color: OH.inkSoft),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: OH.disc + OH.gap),
            child: Text(
              strings.inlineEditHint,
              style: OH.itemText.copyWith(fontSize: 12, color: OH.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

/// "+N" past the last alert row: N more alerts wait their turn. A small
/// white pill at the disc column's width, so it continues the stack's
/// column of discs without reading as one more item; flat (the One Lift
/// Rule) and colourless, since waiting is no state of its own.
class QueueMark extends StatelessWidget {
  const QueueMark({super.key, required this.count});

  final int count;

  static double get height => OH.unit * 6 * OH.scale;

  /// The mark with the gap that sets it off the rows.
  static double get slot => OH.rowGap + height;

  @override
  Widget build(BuildContext context) {
    final text = strings.queued(count);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: text,
      child: Tooltip(
        message: text,
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 600),
        child: Container(
          height: height,
          constraints: BoxConstraints(minWidth: OH.disc),
          padding: EdgeInsets.symmetric(horizontal: OH.unit * 2 * OH.scale),
          decoration: ShapeDecoration(
            color: OH.ground.withValues(alpha: 0.94),
            shape: const StadiumBorder(),
          ),
          // Hugs the figure; a plain alignment would stretch the pill.
          child: Align(
            widthFactor: 1,
            child: Text(
              '+$count',
              style: OH.timeText.copyWith(
                fontSize: OH.userSize - 2,
                color: OH.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Green slot at either end of the list for adding a new item.
class AddSlot extends StatelessWidget {
  // Not const, so a const slot cannot skip rebuilds when the language or
  // font changes.
  // ignore: prefer_const_constructors_in_immutables
  AddSlot({super.key, this.fade = 1});

  final double fade;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: OH.stripWidth,
      height: OH.stripHeight,
      decoration: ShapeDecoration(
        color: OH.addFill.withValues(alpha: 0.94 + 0.06 * fade),
        shape: const StadiumBorder(
          side: BorderSide(color: OH.addInk, width: 1.5),
        ),
      ),
      alignment: Alignment.center,
      child: Opacity(
        opacity: fade,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 20 * OH.scale, color: OH.addInk),
            SizedBox(width: OH.unit * OH.scale),
            Text(
              strings.newItem,
              style: OH.itemText.copyWith(color: OH.addInk),
            ),
          ],
        ),
      ),
    );
  }
}
