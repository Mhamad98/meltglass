import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/surface.dart';
import 'common.dart';
import 'text.dart';

/// A small drop on the corner of something, with a number in it.
///
/// It is squeezed out of [child] when there is something to count, swells when the
/// number changes, and is drawn back in when nothing is left.
///
/// ```dart
/// MeltBadge(
///   count: unread,
///   semanticsLabel: '$unread new messages',
///   child: const Icon(Icons.mail),
/// )
/// ```
class MeltBadge extends StatefulWidget {
  /// A badge that counts. With a [count] of 0 it is gone.
  const MeltBadge({
    super.key,
    required this.child,
    required int this.count,
    this.most = 99,
    this.format,
    this.color = const Color(0xFFF0352B),
    this.foreground,
    this.fontSize = 12,
    this.offset = Offset.zero,
    this.semanticsLabel,
  }) : shown = count > 0;

  /// A badge without a number, for something that is only new.
  const MeltBadge.dot({
    super.key,
    required this.child,
    this.shown = true,
    this.color = const Color(0xFFF0352B),
    this.fontSize = 12,
    this.offset = Offset.zero,
    this.semanticsLabel,
  }) : count = null,
       most = 99,
       format = null,
       foreground = null;

  /// What the badge sits on.
  final Widget child;

  /// How many there are, or null for a dot.
  final int? count;

  /// The highest number that is written out. Above it there is a plus.
  final int most;

  /// Writes out the number, such as with the digits of another script.
  final String Function(int count)? format;

  /// Whether there is a badge.
  final bool shown;

  /// Colours the drop.
  final Color color;

  /// Colour of the number. Chosen for contrast by default.
  final Color? foreground;

  /// Size of the number before text scaling. The drop is made to fit.
  final double fontSize;

  /// Moves the drop from the corner: outwards, and down.
  final Offset offset;

  /// What screen readers say after [child]. The number by default.
  final String? semanticsLabel;

  @override
  State<MeltBadge> createState() => _MeltBadgeState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('count', count, defaultValue: null))
      ..add(FlagProperty('shown', value: shown, ifFalse: 'hidden'));
  }
}

class _MeltBadgeState extends State<MeltBadge> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltSpring _here = _motion.spring(widget.shown ? 1 : 0, _out);
  late final MeltSpring _pop = _motion.spring(0, Springs.wobble);
  MeltSpring? _wide;

  static const _out = MeltSpringSpec(13, 0.5);

  /// What it said last, while it is drawn back in.
  late String _text = _write();

  String _write() {
    final n = widget.count;
    if (n == null) return '';
    String say(int n) => widget.format?.call(n) ?? '$n';
    return n > widget.most ? '${say(widget.most)}+' : say(n);
  }

  TextStyle get _style => DefaultTextStyle.of(context).style.copyWith(
    fontSize: widget.fontSize,
    fontWeight: FontWeight.w700,
    height: 1.1,
    letterSpacing: 0,
    color: widget.foreground ?? readableOn(widget.color),
    decoration: TextDecoration.none,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  bool get _dot => widget.count == null;
  double get _h => _dot
      ? widget.fontSize * 0.86
      : MediaQuery.textScalerOf(context).scale(widget.fontSize) * 1.62;
  double get _natural => _dot ? _h : math.max(measureLabel(context, _text, _style) + _h * 0.62, _h);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    final width = _natural;
    final wide = _wide ??= _motion.spring(width, Springs.fit);
    if (width != wide.target) _motion.to(wide, width);
  }

  @override
  void didUpdateWidget(MeltBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown) _text = _write();
    if (widget.shown != oldWidget.shown) {
      _motion.to(_here, widget.shown ? 1 : 0, widget.shown ? _out : const MeltSpringSpec(17));
    } else if (widget.shown && widget.count != oldWidget.count) {
      _motion.kick(_pop, 7);
    }
    final width = _natural;
    if (width == _wide!.target) return;
    // Out of sight there is nothing to stretch.
    _here.value < 0.05 ? _motion.jump(_wide!, width) : _motion.to(_wide!, width);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  /// The drop, from the top corner on the trailing side of a box of [size].
  Rect _drop(Size size) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final here = _here.value;
    final grow = math.max(here, 0.0) * (1 + 0.16 * _pop.value);
    final out = Offset(
      size.width - _h * 0.12 + widget.offset.dx + (_wide!.value - _h) / 2,
      _h * 0.12 + widget.offset.dy,
    );
    final at = Offset.lerp(out + Offset(-_h * 0.75, _h * 0.75), out, here)!;
    return Rect.fromCenter(
      center: Offset(rtl ? size.width - at.dx : at.dx, at.dy),
      width: mix(_h, _wide!.value, here.clamp(0.0, 1.0)) * grow,
      height: _h * grow * (1 - 0.05 * _pop.value),
    );
  }

  MeltFrame _frame(Size size) {
    final drop = _drop(size);
    final here = _here.value.clamp(0.0, 1.0);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // What it is squeezed out of: gone as soon as the drop has come free.
    final left = math.sin(here * math.pi) * _h * 0.62;
    return MeltFrame(
      body: drop,
      radius: _h,
      drops: [
        if (left > 0.5)
          MeltDrop(
            Offset(rtl ? _h * 0.8 : size.width - _h * 0.8, _h * 0.8) + Offset(0, widget.offset.dy),
            Size.square(left),
          ),
      ],
      melt: left * 0.9,
      material: MeltMaterial.tinted(
        widget.color,
      ).copyWith(bend: 5, shadow: 0.22, shadowDrop: 1.5, shadowSoftness: 4),
      opacity: smooth(0.02, 0.2, _here.value),
    );
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: Semantics(
              // A node of its own, so that it is read after the child, whatever that is.
              container: true,
              label: widget.shown ? widget.semanticsLabel ?? (_dot ? null : _text) : null,
              excludeSemantics: true,
              child: RepaintBoundary(
                child: MeltSurface(
                  repaint: _motion,
                  frame: _frame,
                  child: _dot
                      ? null
                      : Flow(
                          clipBehavior: Clip.none,
                          delegate: _OnDrop(this, _motion),
                          children: [
                            MeltText(
                              _text,
                              style: _style,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Keeps the number in the middle of its drop, and as large as it.
class _OnDrop extends FlowDelegate {
  _OnDrop(this.state, Listenable repaint) : super(repaint: repaint);

  final _MeltBadgeState state;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final drop = state._drop(context.size);
    final size = context.getChildSize(0)!;
    final here = state._here.value;
    if (here < 0.05) return;
    final scale = drop.height / state._h;
    context.paintChild(
      0,
      opacity: smooth(0.3, 0.8, here),
      transform: Matrix4.identity()
        ..translateByDouble(drop.center.dx, drop.center.dy, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1)
        ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1),
    );
  }

  @override
  bool shouldRepaint(_OnDrop old) => true;
}
