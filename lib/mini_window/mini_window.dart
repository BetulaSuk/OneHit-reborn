import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../config.dart';
import '../item/info_item.dart';
import '../item/info_item_view.dart';
import '../item/item_cards.dart';
import '../item/item_gestures.dart';
import '../item/item_store.dart';
import '../shell/regions.dart';
import '../shell/scroll_steps.dart';
import '../shell/shell_actions.dart';
import '../strings.dart';
import '../theme/controls.dart';
import '../theme/tokens.dart';

/// The always-on-top strip. At rest it shows the pinned item (plus any
/// ended reminders above it). On hover, neighbouring items fade in above
/// and below the strip, which itself never moves.
///
/// Fills the shell's screen-sized stack and draws itself at [anchor].
class MiniWindow extends StatefulWidget {
  const MiniWindow({
    super.key,
    required this.store,
    required this.anchor,
    required this.actions,
    this.config = const OneHitConfig(),
    this.dropTarget,
    this.frozen = false,
  });

  final ItemStore store;

  /// Window-local position of the strip's top-left corner.
  final Offset anchor;
  final ShellActions actions;
  final OneHitConfig config;

  /// Id of the item an outside drag is hovering.
  final String? dropTarget;

  /// True while an item is being dragged to a tag zone or the dial is open:
  /// hover and scrolling pause.
  final bool frozen;

  /// Where the strip's block starts: at the anchor, raised when the inline
  /// editor or a detail card would run off the bottom of the screen. The
  /// anchor itself stays, so the strip returns once the block shrinks.
  static double topFor(double anchorY, double block, double screenHeight) {
    const edge = OH.unit * 2;
    if (block <= OH.stripHeight) return anchorY;
    return math.max(edge, math.min(anchorY, screenHeight - block - edge));
  }

  /// Most alert rows shown at once. The rest wait, in order, behind a
  /// [QueueMark], and step in as rows leave.
  static const maxAlertRows = 6;

  /// How many of [count] alerts show as rows, and whether they stack below
  /// the strip, given the room [above] and [below] it. They go above when
  /// they fit there, else below; when neither side holds them, on the
  /// roomier side with as many rows as fit, the rest counted in the mark.
  static ({int shown, bool below}) alertPlan(
    int count,
    double above,
    double below,
  ) {
    final want = math.min(count, maxAlertRows);
    double need(int rows) =>
        rows * OH.rowPitch + (rows < count ? QueueMark.slot : 0);
    if (need(want) <= above) return (shown: want, below: false);
    if (need(want) <= below) return (shown: want, below: true);
    final roomier = below > above;
    final space = roomier ? below : above;
    final fit = ((space - QueueMark.slot) / OH.rowPitch).floor();
    return (shown: fit.clamp(0, want), below: roomier);
  }

  @override
  State<MiniWindow> createState() => MiniWindowState();
}

class MiniWindowState extends State<MiniWindow>
    with TickerProviderStateMixin, WindowListener {
  /// Hover wanted: the area grows to hold the preview rows.
  bool _expanded = false;

  /// Preview rows visible; trails [_expanded] so rows fade instead of pop.
  bool _preview = false;

  bool _moving = false;
  Timer? _leave;

  /// Bumped on every hover change so a pending expand or collapse can tell
  /// it has gone stale.
  int _hoverGen = 0;

  // Touch has no hover or wheel: a tap on the strip opens the preview, a
  // drag that starts on a preview row scrolls it, and it closes by itself.
  static const _touchLinger = Duration(seconds: 5);
  PointerDeviceKind _lastKind = PointerDeviceKind.mouse;
  bool _downOnStrip = false;
  int? _dragPointer;
  Duration _dragDownTime = Duration.zero;
  Offset _dragFrom = Offset.zero;
  double _dragStart = 0;
  bool _dragging = false;

  InfoItem? _editing;
  final _editText = TextEditingController();
  final _editFocus = FocusNode();

  /// Scroll position in rows. 0 = pinned item at the strip, -1 and
  /// `visible.length` are the add slots at either end.
  late final AnimationController _scroll = AnimationController.unbounded(
    vsync: this,
  );
  double _target = 0;

  int get _radius => widget.config.previewRadius;

  ItemStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStore);
    windowManager.addListener(this);
  }

  @override
  void didUpdateWidget(MiniWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.frozen && !oldWidget.frozen) _collapseNow();
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    windowManager.removeListener(this);
    _leave?.cancel();
    _scroll.dispose();
    _editText.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  void _onStore() {
    final editing = _editing;
    if (editing != null && _store.byId(editing.id) == null) _editing = null;
    setState(() {});
  }

  @override
  void onWindowBlur() {
    if (_editing != null) _commit();
  }

  // Editing --------------------------------------------------------------

  /// Opens the strip for typing into [item] (pinning it first).
  Future<void> edit(InfoItem item) async {
    if (item != _store.pinned) _store.pin(item);
    _collapseNow();
    setState(() {
      _editing = item;
      _editText.text = item.text;
      _editText.selection = TextSelection.collapsed(offset: item.text.length);
    });
    await windowManager.focus();
    _editFocus.requestFocus();
  }

  void _create() {
    final item = _store.create();
    edit(item);
  }

  void _commit() {
    final item = _editing;
    if (item == null) return;
    final text = _editText.text.trim();
    setState(() => _editing = null);
    if (text.isEmpty) {
      // The window commits on blur too, so a cleared field may only mean
      // the user went to copy something.
      _store.settleEmptyText(item, item.text);
    } else if (text != item.text) {
      _store.setText(item, text);
    }
  }

  void _cancel() {
    final item = _editing;
    if (item == null) return;
    setState(() => _editing = null);
    if (item.text.isEmpty) _store.settleEmptyText(item, '');
  }

  // Hover ----------------------------------------------------------------

  bool get _busy => _editing != null || _moving || widget.frozen;

  /// The pointer came into the block. Only the strip opens the preview:
  /// opening it from an alert row would swap that row for a preview row
  /// under the pointer. Back over rows still fading out keeps them.
  void _enterBlock() {
    _leave?.cancel();
    if (_expanded) _enter();
  }

  void _enter() {
    _leave?.cancel();
    if (_busy) return;
    final gen = ++_hoverGen;
    if (!_expanded) {
      setState(() => _expanded = true);
      // One frame with the rows transparent, so they fade in.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && gen == _hoverGen && _expanded) {
          setState(() => _preview = true);
        }
      });
    } else if (!_preview) {
      // Back while the rows were fading out: keep them.
      setState(() => _preview = true);
    }
  }

  void _exit() {
    if (_moving) return;
    _leave?.cancel();
    _leave = Timer(const Duration(milliseconds: 140), () async {
      if (!mounted || _moving) return;
      final gen = ++_hoverGen;
      setState(() => _preview = false);
      _scrollTo(0);
      await Future<void>.delayed(OH.settle);
      if (!mounted || gen != _hoverGen) return;
      setState(() => _expanded = false);
    });
  }

  void _collapseNow() {
    _leave?.cancel();
    _hoverGen++;
    _scroll.value = 0;
    _target = 0;
    if (_expanded || _preview) {
      setState(() {
        _expanded = false;
        _preview = false;
      });
    }
  }

  void _scrollTo(double target) {
    _target = target;
    _scroll.animateTo(target, duration: OH.settle, curve: Curves.easeOutExpo);
  }

  void _onScroll(int direction) {
    if (!_preview || _busy) return;
    // Wheel down always moves the rows up, whichever way the list runs.
    final step = direction * (_flipped ? -1 : 1);
    final n = _store.visible.length;
    final next = (_target + step).clamp(-1.0, n.toDouble());
    if (next != _target) _scrollTo(next);
  }

  void _onPointerDown(PointerDownEvent e) {
    _lastKind = e.kind;
    final onStrip = _downOnStrip;
    _downOnStrip = false;
    if (e.buttons & kMiddleMouseButton != 0) _scrollTo(0);
    if (e.kind != PointerDeviceKind.touch || !_preview) return;
    _lingerTouch();
    if (onStrip || _busy) return;
    _dragPointer = e.pointer;
    _dragDownTime = e.timeStamp;
    _dragFrom = e.position;
    _dragging = false;
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _dragPointer || _busy) return;
    if (!_dragging) {
      // Held first: that is a tag drag, not a scroll.
      if (e.timeStamp - _dragDownTime > kLongPressTimeout) return;
      if ((e.position.dy - _dragFrom.dy).abs() < kTouchSlop) return;
      _dragging = true;
      _dragFrom = e.position;
      _dragStart = _scroll.value;
    }
    final dir = _flipped ? -1 : 1;
    final rows = (e.position.dy - _dragFrom.dy) / OH.rowPitch;
    final n = _store.visible.length;
    _target = (_dragStart - dir * rows).clamp(-1.0, n.toDouble());
    _scroll.value = _target;
    _lingerTouch();
  }

  void _onPointerEnd(PointerEvent e) {
    if (e.pointer != _dragPointer) return;
    _dragPointer = null;
    if (!_dragging) return;
    _dragging = false;
    _scrollTo(_scroll.value.roundToDouble());
  }

  /// A touch tap on the strip opens or closes the preview.
  void _touchPreview() {
    if (_lastKind != PointerDeviceKind.touch) return;
    if (_preview) {
      _exit();
      return;
    }
    _enter();
    _lingerTouch();
  }

  void _lingerTouch() {
    _leave?.cancel();
    _leave = Timer(_touchLinger, _exit);
  }

  void _select(InfoItem item, int index) {
    final offset = index - _scroll.value;
    if (item != _store.pinned) _store.pin(item);
    widget.actions.select(item);
    _scroll.value = -offset;
    _scrollTo(0);
  }

  // Moving and tag dragging ----------------------------------------------

  void _moveStart() {
    _moving = true;
    _leave?.cancel();
    widget.actions.holdFull();
  }

  void _moveEnd() {
    if (!_moving) return;
    _moving = false;
    widget.actions.releaseFull();
    widget.actions.moveDone();
  }

  /// Gestures for a row; [strip] rows also move the window and open the
  /// list on double click.
  Widget _gestures({
    required InfoItem? item,
    required bool strip,
    required Widget child,
    VoidCallback? onTap,
  }) {
    final actions = widget.actions;
    final gestures = Builder(
      builder: (context) => ItemGestures(
        onTap: onTap,
        onDoubleTap: strip ? actions.openList : null,
        onSecondaryTap: item == null ? null : () => edit(item),
        onLongPressStart: item == null
            ? null
            : (p) => actions.tagDragStart(item, globalRect(context), p),
        onPanStart: strip ? _moveStart : null,
        onPanUpdate: strip ? actions.moveBy : null,
        onPanEnd: strip ? _moveEnd : null,
        child: child,
      ),
    );
    if (!strip) return gestures;
    // Runs before the outer listener sees the same press.
    return Listener(onPointerDown: (_) => _downOnStrip = true, child: gestures);
  }

  // Layout ---------------------------------------------------------------

  Color? _ringFor(InfoItem item) =>
      widget.dropTarget == item.id ? OH.ink : null;

  double get _stripBlock => _blockFor(expanded: _expanded);

  double _blockFor({required bool expanded}) {
    if (_editing != null) return InlineEditor.height;
    final pinned = _store.pinned;
    if (!expanded && pinned != null && pinned.detail) {
      return OH.stripHeight +
          DetailCard.extraFor(
            pinned,
            widget.config.detailHeight,
            MediaQuery.sizeOf(context).height,
            MediaQuery.textScalerOf(context),
          );
    }
    return OH.stripHeight;
  }

  // From the resting block, so hovering a raised detail card (which folds
  // it to the strip) leaves the strip where it is.
  double get _top => MiniWindow.topFor(
    widget.anchor.dy,
    _blockFor(expanded: false),
    MediaQuery.sizeOf(context).height,
  );

  /// Rows that fit on screen above and below the strip.
  (int, int) get _room {
    final top = _top;
    final bottom = MediaQuery.sizeOf(context).height - top - OH.stripHeight;
    return (
      math.max(0, top ~/ OH.rowPitch),
      math.max(0, bottom ~/ OH.rowPitch),
    );
  }

  /// Preview rows above and below the strip: [_radius] each way, except
  /// that rows with no room near a screen edge go to the other side.
  (int, int) get _reach {
    final (up, down) = _room;
    final total = 2 * _radius;
    final below = math.min<int>(total - math.min(_radius, up), down);
    return (math.min<int>(total - below, up), below);
  }

  /// Near the bottom edge the list runs upward: the items after the pinned
  /// one stack above the strip instead of off screen below it.
  bool get _flipped {
    final (up, down) = _room;
    return down < _radius && up > down;
  }

  @override
  Widget build(BuildContext context) {
    // The store keeps every alert; only the first six are drawn, so the
    // shell's announcements and the API still see the ones that wait.
    final alerts = _editing == null ? _store.alerts : const <InfoItem>[];
    final block = _stripBlock;
    final stripTop = _top;
    final plan = MiniWindow.alertPlan(
      alerts.length,
      stripTop,
      MediaQuery.sizeOf(context).height - stripTop - block,
    );
    final shown = alerts.sublist(0, plan.shown);
    final queued = alerts.length - shown.length;
    // Alert rows stack above the strip, or below it near the top edge.
    final alertsBelow = plan.below;
    final alertRows =
        shown.length * OH.rowPitch + (queued > 0 ? QueueMark.slot : 0);
    final (up, down) = _reach;
    final double above = _expanded
        ? up * OH.rowPitch
        : (alertsBelow ? 0 : alertRows);
    final double below = _expanded
        ? down * OH.rowPitch
        : (alertsBelow ? alertRows : 0);

    return Stack(
      children: [
        Positioned(
          left: widget.anchor.dx,
          top: stripTop - above,
          width: OH.stripWidth,
          height: above + block + below,
          child: HitRegion(
            radius: OH.radius,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerEnd,
              onPointerCancel: _onPointerEnd,
              child: ScrollSteps(
                wheel: 40,
                pan: 40,
                onStep: _onScroll,
                child: MouseRegion(
                  hitTestBehavior: HitTestBehavior.opaque,
                  onEnter: (_) => _enterBlock(),
                  onExit: (_) => _exit(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: _expanded
                        ? [_previewRows(above, up, down)]
                        : _restRows(
                            shown,
                            queued,
                            above,
                            alertsBelow,
                            block,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _restRows(
    List<InfoItem> alerts,
    int queued,
    double stripTop,
    bool alertsBelow,
    double block,
  ) {
    final store = _store;
    final pinned = store.pinned;
    final editing = _editing;

    final Widget strip;
    if (editing != null) {
      strip = InlineEditor(
        item: editing,
        controller: _editText,
        focusNode: _editFocus,
        onCommit: _commit,
        onCancel: _cancel,
      );
    } else if (pinned == null) {
      strip = _gestures(
        item: null,
        strip: true,
        onTap: _create,
        child: AddSlot(),
      );
    } else {
      strip = _gestures(
        item: pinned,
        strip: true,
        onTap: _touchPreview,
        child: pinned.detail
            ? DetailCard(
                item: pinned,
                now: store.now,
                height: widget.config.detailHeight,
                screenHeight: MediaQuery.sizeOf(context).height,
                onTimeTap: () => store.toggleTime(pinned),
                ring: _ringFor(pinned),
              )
            : InfoItemView(
                item: pinned,
                now: store.now,
                onTimeTap: () => store.toggleTime(pinned),
                ring: _ringFor(pinned),
              ),
      );
    }

    // The mark sits past the last row, at the stack's far end.
    final lead = !alertsBelow && queued > 0 ? QueueMark.slot : 0.0;
    return [
      for (var k = 0; k < alerts.length; k++)
        Positioned(
          left: 0,
          top: alertsBelow
              ? stripTop + block + OH.rowGap + k * OH.rowPitch
              : lead + k * OH.rowPitch,
          child: _alertRow(alerts[k]),
        ),
      if (queued > 0)
        Positioned(
          // On the disc column.
          left: OH.padStart,
          top: alertsBelow
              ? stripTop + block + alerts.length * OH.rowPitch + OH.rowGap
              : 0,
          child: QueueMark(count: queued),
        ),
      Positioned(left: 0, top: stripTop, child: strip),
      // Hovering the strip opens the preview; hovering an alert row or a
      // detail card's text below the strip does not, so neither is swapped
      // for a preview row under the pointer.
      Positioned(
        left: 0,
        top: stripTop,
        width: OH.stripWidth,
        height: OH.stripHeight,
        child: MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.translucent,
          onEnter: (_) => _enter(),
        ),
      ),
    ];
  }

  /// An ended reminder or a plugin alert beside the strip. A click, Enter or
  /// Space, or Narrator's activate brings its item to the front; one with
  /// the detail tag then grows into its card. Its disc is a second button,
  /// the next Tab stop after the row, that sinks the item.
  Widget _alertRow(InfoItem item) {
    void bringForward() => _store.pin(item);
    void sink() => _store.setSunk(item, true);
    return FocusRing(
      onActivate: bringForward,
      cursor: SystemMouseCursors.click,
      child: Semantics(
        container: true,
        button: true,
        hint: strings.bringToFront,
        onTap: bringForward,
        child: _gestures(
          item: item,
          strip: false,
          onTap: bringForward,
          child: InfoItemView(
            item: item,
            now: _store.now,
            lifted: false,
            ring: _ringFor(item),
            onSink: sink,
          ),
        ),
      ),
    );
  }

  Widget _previewRows(double stripTop, int up, int down) {
    final store = _store;
    final items = store.visible;
    final dir = _flipped ? -1 : 1;
    return AnimatedBuilder(
      animation: _scroll,
      builder: (context, _) {
        final pos = _scroll.value;
        final rows = <(double, Widget)>[];
        for (var i = -1; i <= items.length; i++) {
          // Rows from the strip, negative above it.
          final r = dir * (i - pos);
          final d = r.abs();
          final reach = r < 0 ? up : down;
          if (d > reach + 0.5) continue;
          final atStrip = d < 0.5;
          final fade = atStrip ? 1.0 : _fade(d, reach);
          final item = (i >= 0 && i < items.length) ? items[i] : null;
          final Widget view;
          if (item == null) {
            view = _gestures(
              item: null,
              strip: false,
              onTap: _create,
              child: AddSlot(fade: fade),
            );
          } else {
            view = _gestures(
              item: item,
              strip: atStrip,
              // Includes the row scrolled into the strip's slot: clicking
              // it pins it, and a touch tap there also closes the preview.
              onTap: () {
                _select(item, i);
                if (atStrip) _touchPreview();
              },
              child: InfoItemView(
                item: item,
                now: store.now,
                lifted: atStrip,
                fade: fade,
                ring: _ringFor(item),
                onTimeTap: () => store.toggleTime(item),
              ),
            );
          }
          rows.add((
            d,
            Positioned(
              key: ValueKey(item?.id ?? 'add$i'),
              left: 0,
              top: stripTop + r * OH.rowPitch,
              child: AnimatedOpacity(
                opacity: atStrip || _preview ? 1 : 0,
                duration: OH.quick,
                child: MouseRegion(
                  cursor: atStrip
                      ? MouseCursor.defer
                      : SystemMouseCursors.click,
                  child: view,
                ),
              ),
            ),
          ));
        }
        // Nearest rows paint last so the strip sits on top.
        rows.sort((a, b) => b.$1.compareTo(a.$1));
        return Stack(
          clipBehavior: Clip.none,
          children: [for (final r in rows) r.$2],
        );
      },
    );
  }

  /// 1 at the strip, falling to ~0.25 at the preview edge [reach] rows
  /// away (slower when one side holds more than two rows).
  double _fade(double d, int reach) {
    if (reach == 0) return 0;
    final step = math.min(0.375, 0.75 / reach);
    return (1 - step * d).clamp(0.0, 1.0) *
        (d > reach ? (reach + 0.5 - d) * 2 : 1);
  }
}
