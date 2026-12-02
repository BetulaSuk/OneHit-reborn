import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../plugin.dart';
import '../strings.dart';
import '../theme/controls.dart';
import '../theme/tokens.dart';
import 'info_item.dart';

/// One item drawn as a pill: icon disc, text, and (when timed) the
/// remaining time. A countdown fills the pill from the left like an
/// unrolled activity ring.
class InfoItemView extends StatelessWidget {
  const InfoItemView({
    super.key,
    required this.item,
    required this.now,
    this.onTimeTap,
    this.lifted = true,
    this.fade = 1,
    this.ring,
    this.onSink,
  });

  final InfoItem item;
  final DateTime now;
  final VoidCallback? onTimeTap;

  /// Makes the disc its own button that sinks the item (alert rows). The
  /// rest of the row keeps whatever its parent does with a click.
  final VoidCallback? onSink;

  /// The pinned strip casts a shadow; preview rows sit flatter.
  final bool lifted;

  /// Preview rows fade with distance from the strip. The ground stays
  /// near-opaque so the desktop never reads through; the ink fades and the
  /// lap pales toward its own track, keeping its state hue.
  final double fade;

  /// Outline for the selected row or a drop target.
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final time = item.time;
    final state = time?.state(now);
    final ended = state == TimeState.ended;
    // A plugin item borrows a state's look; a hand-set countdown wins.
    final tone = time == null ? toneLook(pluginTone(item), fade) : null;
    // The track (or the ended fill) is the pill's own ground. Painting it
    // over a white ground inside the clip leaves the white's antialiased
    // edge showing as a fringe around the pill.
    final ground = switch (state) {
      null => tone?.ground ?? OH.ground,
      TimeState.running => OH.runTrack,
      TimeState.paused => OH.pauseTrack,
      TimeState.ended => Color.lerp(OH.endTrack, OH.endRing, fade)!,
    };

    return MetaData(
      metaData: ItemTag(item.id),
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: OH.stripWidth,
        height: OH.stripHeight,
        decoration: ShapeDecoration(
          color: ground.withValues(alpha: 0.94 + 0.06 * fade),
          shape: const StadiumBorder(),
          shadows: lifted ? OH.lift : const [],
        ),
        foregroundDecoration: ring == null
            ? null
            : ShapeDecoration(
                shape: StadiumBorder(side: BorderSide(color: ring!, width: 2)),
              ),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (time != null && !ended)
                CustomPaint(
                  painter: LapPainter(
                    remaining: time.remaining(now),
                    state: state!,
                    fade: fade,
                  ),
                ),
              Opacity(
                opacity: fade,
                child: Padding(
                  padding: EdgeInsets.only(left: OH.padStart, right: OH.padEnd),
                  child: Row(
                    children: [
                      if (onSink case final sink?)
                        SinkDisc(item: item, ink: tone?.glyph, onSink: sink)
                      else
                        ItemDisc(item: item, ink: tone?.glyph),
                      SizedBox(width: OH.gap),
                      Expanded(
                        child: Text(
                          item.text.isEmpty ? strings.emptyItem : oneLine(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ended
                              ? OH.itemText.copyWith(color: endInk(fade))
                              : tone != null
                              ? OH.itemText.copyWith(color: tone.ink)
                              : item.text.isEmpty
                              ? OH.itemText.copyWith(color: OH.inkSoft)
                              : OH.itemText,
                        ),
                      ),
                      if (time != null) ...[
                        SizedBox(width: OH.unit * 2 * OH.scale),
                        _TimeCell(
                          remaining: time.remaining(now),
                          state: state!,
                          fade: fade,
                          onTap: onTimeTap,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Whether a plugin owns [item]; its text is a headline, then a body on the
/// lines after it (see `PluginNotice.body`).
bool isPluginItem(InfoItem item) => item.extra[PluginExtra.plugin] != null;

/// What a one-line view shows: a plugin item's headline alone, so its body
/// never trails after it as an ellipsis. Other items keep their own text.
String oneLine(InfoItem item) =>
    isPluginItem(item) ? headlineOf(item.text) : item.text;

String headlineOf(String text) {
  final end = text.indexOf('\n');
  return end < 0 ? text : text.substring(0, end);
}

/// A plugin item's body: everything after the headline's line, or ''.
String bodyOf(String text) {
  final end = text.indexOf('\n');
  return end < 0 ? '' : text.substring(end + 1).trim();
}

/// Marks an item's pill so a drop from another app can find the item under
/// the pointer.
class ItemTag {
  const ItemTag(this.id);
  final String id;
}

/// White on the full red pill; red once the pill has paled toward its track.
Color endInk(double fade) => Color.lerp(OH.endRing, OH.endInk, fade)!;

/// How a plugin item's pill is coloured: each [PluginTone] borrows an
/// existing state's look, so hue still only says running, paused or ended
/// (DESIGN.md, the Borrowed State Rule).
typedef ToneLook = ({Color ground, Color ink, Color glyph});

/// The look for [tone] at [fade] (Pale-Toward-Track: the ended red pales
/// toward its track; the amber track stays and only the ink fades, which
/// the view does with opacity). Null for items without a tone.
ToneLook? toneLook(PluginTone? tone, [double fade = 1]) => switch (tone) {
  null => null,
  // Waiting on the user: the paused track and amber ink, glyph included,
  // so the whole line reads as one ink on the amber ground.
  PluginTone.attention => (
    ground: OH.pauseTrack,
    ink: OH.pauseInk,
    glyph: OH.pauseInk,
  ),
  // Stopped or failed: the ended pill. The glyph stays ink on its grey disc,
  // as on an ended countdown.
  PluginTone.stopped => (
    ground: Color.lerp(OH.endTrack, OH.endRing, fade)!,
    ink: endInk(fade),
    glyph: OH.ink,
  ),
  // Finished, nothing wrong: an untimed item.
  PluginTone.done => (ground: OH.ground, ink: OH.ink, glyph: OH.ink),
};

/// The item's image, or its glyph on a grey disc. A plugin's picture for
/// the item's icon (an agent's logo) stands in for the glyph: drawn as a
/// silhouette in the glyph's ink at the glyph's size, so it carries no
/// colour of its own (DESIGN.md, the Borrowed State Rule). The glyph comes
/// back if the picture fails to load.
class ItemDisc extends StatelessWidget {
  const ItemDisc({super.key, required this.item, this.size, this.ink});

  final InfoItem item;

  /// Defaults to [OH.disc].
  final double? size;

  /// The glyph's colour; defaults to [OH.ink].
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final size = this.size ?? OH.disc;
    final image = item.image;
    final ink = this.ink ?? OH.ink;
    final glyph = Icon(item.glyph, size: size * 0.56, color: ink);
    final mark = image == null ? pluginImages[item.icon] : null;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: OH.discFill,
        image: image == null
            ? null
            : DecorationImage(
                image: MemoryImage(image),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
              ),
      ),
      alignment: Alignment.center,
      child: image != null
          ? null
          : mark == null
          ? glyph
          : Image(
              image: mark,
              // The marks keep a thin margin in their square, so at the
              // glyph's box they sit at a glyph's optical size.
              width: size * 0.56,
              height: size * 0.56,
              fit: BoxFit.contain,
              color: ink,
              colorBlendMode: BlendMode.srcIn,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => glyph,
            ),
    );
  }
}

/// An alert row's disc as a button of its own: a click, Enter or Space on
/// it, or Narrator's activate, sinks the item. Hovered, pressed or focused
/// by keyboard, the disc turns ink and its mark gives way to the sink arrow
/// (the side editor's sink glyph), so it reads apart from the row around
/// it, whose click brings the item to the front.
class SinkDisc extends StatefulWidget {
  const SinkDisc({
    super.key,
    required this.item,
    required this.onSink,
    this.ink,
  });

  final InfoItem item;
  final VoidCallback onSink;
  final Color? ink;

  @override
  State<SinkDisc> createState() => _SinkDiscState();
}

class _SinkDiscState extends State<SinkDisc> {
  bool _hover = false;
  bool _focus = false;
  bool _down = false;

  void _set(VoidCallback change) {
    if (mounted) setState(change);
  }

  @override
  Widget build(BuildContext context) {
    final size = OH.disc;
    final on = _hover || _focus || _down;
    return FocusRing(
      circle: true,
      onActivate: widget.onSink,
      cursor: SystemMouseCursors.click,
      onHighlight: (v) => _set(() => _focus = v),
      child: Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: strings.sinkItem(oneLine(widget.item)),
        onTap: widget.onSink,
        child: Tooltip(
          message: strings.sink,
          excludeFromSemantics: true,
          waitDuration: const Duration(milliseconds: 600),
          child: Listener(
            // The row reads clicks from raw pointer events; this keeps a
            // click on the disc from also bringing the item forward.
            onPointerDown: (e) {
              timeCellPointers
                ..clear()
                ..add(e.pointer);
              _set(() => _down = true);
            },
            onPointerUp: (_) => _set(() => _down = false),
            onPointerCancel: (_) => _set(() => _down = false),
            child: MouseRegion(
              onEnter: (_) => _set(() => _hover = true),
              onExit: (_) => _set(() => _hover = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onSink,
                child: AnimatedScale(
                  scale: _down ? 0.88 : 1,
                  duration: OH.quick,
                  curve: Curves.easeOutExpo,
                  child: SizedBox.square(
                    dimension: size,
                    child: Stack(
                      children: [
                        ItemDisc(item: widget.item, ink: widget.ink),
                        AnimatedOpacity(
                          opacity: on ? 1 : 0,
                          duration: OH.quick,
                          curve: Curves.easeOutExpo,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: OH.ink,
                            ),
                            child: Center(
                              child: Icon(
                                Icons.south_rounded,
                                size: size * 0.56,
                                color: OH.ground,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pointer ids that went down on a time cell or a sink disc. Row gestures
/// skip these, so a click there does only its own thing (and a quick double
/// click on the time does not also open the list).
final Set<int> timeCellPointers = {};

/// Remaining time; click to pause or resume. The pause/play glyph appears
/// on hover and stays while paused.
class _TimeCell extends StatefulWidget {
  const _TimeCell({
    required this.remaining,
    required this.state,
    this.fade = 1,
    this.onTap,
  });

  final Duration remaining;
  final TimeState state;
  final double fade;
  final VoidCallback? onTap;

  @override
  State<_TimeCell> createState() => _TimeCellState();
}

class _TimeCellState extends State<_TimeCell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: OH.settle,
    value: widget.state == TimeState.paused ? 1 : 0,
  );
  bool _hover = false;

  @override
  void didUpdateWidget(_TimeCell old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      // 0 = pause glyph (running), 1 = play glyph (paused).
      if (widget.state == TimeState.paused) {
        _morph.animateTo(1, curve: Curves.easeOutExpo);
      } else if (widget.state == TimeState.running) {
        _morph.animateTo(0, curve: Curves.easeOutExpo);
      }
    }
  }

  @override
  void dispose() {
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final ink = switch (state) {
      TimeState.running => OH.ink,
      TimeState.paused => OH.pauseInk,
      TimeState.ended => endInk(widget.fade),
    };
    final showGlyph =
        state == TimeState.paused || (_hover && state == TimeState.running);
    final interactive = widget.onTap != null && state != TimeState.ended;

    return Listener(
      onPointerDown: interactive
          ? (e) {
              timeCellPointers
                ..clear()
                ..add(e.pointer);
            }
          : null,
      child: MouseRegion(
        cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: interactive ? widget.onTap : null,
          // One node: what a click does, and the time left as its value.
          child: Semantics(
            container: true,
            excludeSemantics: true,
            button: interactive,
            value: formatRemaining(widget.remaining),
            label: switch (state) {
              TimeState.running => strings.pauseCountdown,
              TimeState.paused => strings.resumeCountdown,
              TimeState.ended => strings.countdownEnded,
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedOpacity(
                  opacity: showGlyph ? 1 : 0,
                  duration: OH.quick,
                  child: AnimatedIcon(
                    icon: AnimatedIcons.pause_play,
                    progress: _morph,
                    size: 18 * OH.scale,
                    color: ink,
                  ),
                ),
                SizedBox(width: OH.unit * OH.scale),
                Text(
                  formatRemaining(widget.remaining),
                  style: OH.timeText.copyWith(color: ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `m:ss` under an hour, `h:mm:ss` above.
String formatRemaining(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Fills the pill's track from the left (the track itself is the pill's
/// ground). One lap is one hour; time beyond the first
/// hour is laid over it in a deeper shade, blending in near the lap start
/// and casting a soft shadow at its round cap, like an activity ring
/// passing its own start. Away from the strip ([fade] < 1) every colour
/// pales toward its track, so the pinned strip stays the most saturated.
class LapPainter extends CustomPainter {
  LapPainter({required this.remaining, required this.state, this.fade = 1});

  final Duration remaining;
  final TimeState state;
  final double fade;

  static const double _lap = 3600;

  @override
  void paint(Canvas canvas, Size size) {
    if (state == TimeState.ended) return;

    final (track, fullLap, fullOver) = switch (state) {
      TimeState.running => (OH.runTrack, OH.runLap, OH.runOver),
      _ => (OH.pauseTrack, OH.pauseLap, OH.pauseOver),
    };
    final lap = Color.lerp(track, fullLap, fade)!;
    final over = Color.lerp(track, fullOver, fade)!;

    final laps = remaining.inMilliseconds / 1000 / _lap;
    final first = laps.clamp(0.0, 1.0);
    if (first > 0) {
      final path = _shape(size, _width(size, first));
      canvas.drawShadow(path, const Color(0x33000000), 2, false);
      canvas.drawPath(path, Paint()..color = lap);
    }

    if (laps > 1) {
      final frac = laps - laps.floor();
      final extra = frac == 0 ? 1.0 : frac;
      final w = _width(size, extra);
      final blend = math.min(w, size.height * 1.5);
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [lap, over],
          stops: [0, blend / w],
        ).createShader(Rect.fromLTWH(0, 0, w, size.height));
      final cap = _shape(size, w);
      canvas.drawShadow(cap, const Color(0x55000000), 3, false);
      canvas.drawPath(cap, paint);
    }
  }

  double _width(Size size, double f) =>
      size.height + (size.width - size.height) * f;

  Path _shape(Size size, double w) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, size.height),
        Radius.circular(size.height / 2),
      ),
    );

  @override
  bool shouldRepaint(LapPainter old) =>
      old.remaining != remaining || old.state != state || old.fade != fade;
}
