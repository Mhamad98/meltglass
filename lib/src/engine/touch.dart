import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'surface.dart';

/// What a finger does to a piece of glass.
///
/// Under a finger the glass swells and lights up where it is touched. It is
/// drawn after the finger like gel, less and less the further that goes, and
/// swings back when let go, while the light runs out through it.
///
/// Create one on the [MeltMotion] that repaints the surface, feed it from a
/// [MeltTouchArea], and use [shape] and [light] in the surface's frame:
///
/// ```dart
/// MeltTouchArea(
///   touch: _touch,
///   onTap: _open,
///   child: MeltSurface(
///     repaint: _motion,
///     frame: (size) => MeltFrame(
///       body: _touch.shape(Offset.zero & size),
///       radius: size.height,
///       press: _touch.light(size.height),
///       material: MeltMaterial.clear(),
///     ),
///   ),
/// )
/// ```
class MeltTouch {
  /// Creates the touch of one surface. [reach] is the furthest the glass can be
  /// drawn, in logical pixels.
  MeltTouch(this._motion, {this.reach = 10})
    : _x = _motion.spring(0, _still),
      _y = _motion.spring(0, _still),
      _trailX = _motion.spring(0, _still),
      _trailY = _motion.spring(0, _still),
      _lightX = _motion.spring(0, _glide),
      _lightY = _motion.spring(0, _glide),
      _glow = _motion.spring(0, _rise),
      _spread = _motion.spring(0, _open),
      _hover = _motion.spring(0, _rise),
      _swell = _motion.spring(0, _grow);

  static const _still = MeltSpringSpec(34, 0.82);
  static const _lag = MeltSpringSpec(19, 0.7);
  static const _home = MeltSpringSpec(19, 0.38);
  static const _lagHome = MeltSpringSpec(15, 0.34);
  static const _glide = MeltSpringSpec(30);
  static const _rise = MeltSpringSpec(26);
  static const _fade = MeltSpringSpec(6.5);
  static const _open = MeltSpringSpec(7);
  static const _grow = MeltSpringSpec(25, 0.5);

  final MeltMotion _motion;

  /// The furthest the glass can be drawn.
  double reach;

  final MeltSpring _x;
  final MeltSpring _y;
  final MeltSpring _trailX;
  final MeltSpring _trailY;
  final MeltSpring _lightX;
  final MeltSpring _lightY;
  final MeltSpring _glow;
  final MeltSpring _spread;
  final MeltSpring _hover;
  final MeltSpring _swell;

  Offset? _from;
  bool _fromMiddle = false;

  /// Where the finger landed, while it holds the glass.
  Offset? get from => _from;

  /// Whether a finger holds the glass.
  bool get isHeld => _from != null;

  /// How far the glass is drawn from its place.
  Offset get pull => Offset(_x.value, _y.value);

  /// The same for a part that only hangs on the one that is held: it comes
  /// later, and not as far.
  Offset get trail => Offset(_trailX.value, _trailY.value);

  /// A finger lands at [at], in the surface's coordinates.
  void press(Offset at) {
    _from = at;
    // Under a mouse the light is there already, and only has to come along.
    final lit = _hover.value > 0.3 && !_fromMiddle;
    _fromMiddle = false;
    if (!lit) {
      _motion
        ..jump(_lightX, at.dx)
        ..jump(_lightY, at.dy);
    }
    _motion
      ..jump(_spread, 0)
      ..to(_spread, 0.16)
      ..to(_glow, 1, _rise);
    _light(at);
    if (!_motion.reduced) _motion.to(_swell, 1);
  }

  /// The finger is at [at] now. Where letting go would do nothing, [armed] is
  /// false and the light goes down.
  void move(Offset at, {bool armed = true}) {
    final from = _from;
    if (from == null) return;
    _light(at);
    _motion.to(_glow, armed ? 1 : 0.3, _rise);
    if (_motion.reduced) return;
    final by = at - from;
    final far = by.distance;
    final to = far < 0.01 ? Offset.zero : by / far * reach * (1 - math.exp(-far * 0.5 / reach));
    _motion
      ..to(_x, to.dx, _still)
      ..to(_y, to.dy, _still)
      ..to(_trailX, to.dx * 0.45, _lag)
      ..to(_trailY, to.dy * 0.45, _lag)
      ..to(_swell, armed ? 1 : 0);
  }

  /// The finger has slid on to another piece of the same glass: what it draws is
  /// measured from [at] now.
  void regrip(Offset at) {
    if (_from == null) return;
    _from = at;
    move(at);
  }

  /// The finger is gone.
  void release() {
    if (_from == null) return;
    _from = null;
    _motion
      ..to(_x, 0, _home)
      ..to(_y, 0, _home)
      ..to(_trailX, 0, _lagHome)
      ..to(_trailY, 0, _lagHome)
      ..to(_swell, 0)
      ..to(_glow, 0, _fade)
      ..to(_spread, 1);
  }

  /// A mouse is over the glass at [at], or has left it.
  void hover(Offset? at) {
    if (at != null && !isHeld) {
      if (_hover.value < 0.02 && _glow.value < 0.02) {
        _fromMiddle = false;
        _motion
          ..jump(_lightX, at.dx)
          ..jump(_lightY, at.dy)
          ..jump(_spread, 0);
      }
      _light(at);
    }
    _motion.to(_hover, at == null ? 0 : 1);
  }

  /// Light from the middle, without a touch: something went well.
  void flash() {
    if (_motion.reduced) return;
    _fromMiddle = true;
    _motion
      ..jump(_spread, 0)
      ..to(_spread, 1)
      ..to(_glow, 0, _fade)
      ..kick(_glow, 12);
  }

  void _light(Offset at) => _motion
    ..to(_lightX, at.dx)
    ..to(_lightY, at.dy);

  /// [rest] as the touch leaves it: swollen, and stretched towards [by], which
  /// is [pull] unless given. [share] is how much of the swelling it takes, for a
  /// surface made of several pieces.
  Rect shape(Rect rest, {Offset? by, double share = 1}) {
    final p = by ?? pull;
    final grow =
        math.min(rest.shortestSide * 0.045, 3.2) *
        share *
        (_swell.value + 0.4 * _hover.value * _calm);
    // The side that is drawn goes ahead and the other one stays behind, and what
    // it gains in length it loses in breadth.
    final thinX = p.dy.abs() * 0.14;
    final thinY = p.dx.abs() * 0.14;
    double ahead(double v) => v * 1.3;
    double behind(double v) => v * 0.6;
    return Rect.fromLTRB(
      rest.left - grow + (p.dx < 0 ? ahead(p.dx) : behind(p.dx)) + thinX,
      rest.top - grow + (p.dy < 0 ? ahead(p.dy) : behind(p.dy)) + thinY,
      rest.right + grow + (p.dx > 0 ? ahead(p.dx) : behind(p.dx)) - thinX,
      rest.bottom + grow + (p.dy > 0 ? ahead(p.dy) : behind(p.dy)) - thinY,
    );
  }

  double get _calm => _motion.reduced ? 0 : 1;

  /// The light in glass that is [height] tall, for [MeltFrame.press]. [middle]
  /// is where a [flash] starts from.
  MeltPress? light(double height, {Offset? middle}) {
    final glow = _glow.value.clamp(0.0, 1.6);
    final hover = _hover.value.clamp(0.0, 1.0) * (1 - glow.clamp(0.0, 1.0));
    final amount = glow * 0.38 + hover * 0.14;
    if (amount < 0.002) return null;
    return MeltPress(
      _fromMiddle && middle != null ? middle : Offset(_lightX.value, _lightY.value),
      height * mix(0.75, 4.6, _spread.value.clamp(0.0, 1.0)),
      amount,
    );
  }
}

/// The size [context] had on the last frame. A touch can come between a change and
/// the frame that lays it out, when `context.size` may not be asked.
Size laidOutSize(BuildContext context) => (context.findRenderObject()! as RenderBox).size;

/// Feels for a finger or a mouse on behalf of a [MeltTouch].
///
/// A tap may wander: the glass follows the finger and [onTap] still runs when it
/// is let go on the glass or close by. Further away, letting go does nothing.
/// Inside something that scrolls, scrolling takes the finger over as usual.
class MeltTouchArea extends StatefulWidget {
  /// Creates an area as large as [child].
  const MeltTouchArea({
    super.key,
    required this.touch,
    required this.child,
    this.enabled = true,
    this.accepts,
    this.onDown,
    this.onMove,
    this.onHover,
    this.onTap,
    this.onCancel,
  });

  /// What the finger acts on.
  final MeltTouch touch;

  /// Whether new touches are felt.
  final bool enabled;

  /// Whether a touch that lands at a place is felt. By default all are.
  final bool Function(Offset at)? accepts;

  /// A finger has landed.
  final VoidCallback? onDown;

  /// The finger is somewhere else now. Where letting go would do nothing,
  /// `armed` is false.
  final void Function(Offset at, bool armed)? onMove;

  /// A mouse is over the glass, or with null has left it.
  final ValueChanged<Offset?>? onHover;

  /// It was let go on the glass.
  final VoidCallback? onTap;

  /// It was let go somewhere else, or taken over.
  final VoidCallback? onCancel;

  /// The glass.
  final Widget child;

  @override
  State<MeltTouchArea> createState() => _MeltTouchAreaState();
}

class _MeltTouchAreaState extends State<MeltTouchArea> {
  /// How far from the glass letting go still counts.
  static const _near = 28.0;

  bool _held = false;

  bool _armed(Offset at) => (Offset.zero & laidOutSize(context)).inflate(_near).contains(at);

  @override
  void didUpdateWidget(MeltTouchArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      if (_held) {
        _held = false;
        widget.touch.release();
        // Not while building: the caller may want to rebuild.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onCancel?.call();
        });
      }
      widget.touch.hover(null);
    }
  }

  void _down(TapDownDetails d) {
    if (!widget.enabled || !(widget.accepts?.call(d.localPosition) ?? true)) return;
    _held = true;
    widget.touch.press(d.localPosition);
    widget.onDown?.call();
  }

  void _move(TapMoveDetails d) {
    if (!_held) return;
    final armed = _armed(d.localPosition);
    widget.touch.move(d.localPosition, armed: armed);
    widget.onMove?.call(d.localPosition, armed);
  }

  void _up(TapUpDetails d) {
    if (!_held) return;
    if (!_armed(d.localPosition)) return _cancel();
    _held = false;
    widget.touch.release();
    widget.onTap?.call();
  }

  void _cancel() {
    if (!_held) return;
    _held = false;
    widget.touch.release();
    widget.onCancel?.call();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onHover: (e) {
      if (!widget.enabled) return;
      widget.touch.hover(e.localPosition);
      widget.onHover?.call(e.localPosition);
    },
    onExit: (_) {
      widget.touch.hover(null);
      widget.onHover?.call(null);
    },
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          // Without a slop the finger may go anywhere without losing the glass.
          () => TapGestureRecognizer(
            debugOwner: this,
            preAcceptSlopTolerance: null,
            postAcceptSlopTolerance: null,
          ),
          (r) => r
            ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
            ..onTapDown = _down
            ..onTapMove = _move
            ..onTapUp = _up
            ..onTapCancel = _cancel,
        ),
      },
      child: widget.child,
    ),
  );
}
