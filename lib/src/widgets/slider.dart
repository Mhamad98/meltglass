import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/motion.dart';
import '../engine/surface.dart';
import 'common.dart';
import 'thumb.dart';

/// Picks a value between two others.
///
/// The thumb turns into a lens when it is held. Its value rises out of it as a
/// drop on a neck, swings along behind the finger, and sinks back in when it is
/// let go. With [divisions] the thumb clings to each step and jumps to the next.
///
/// ```dart
/// MeltSlider(
///   value: light,
///   label: 'Light',
///   format: (v) => '${(v * 100).round()}%',
///   onChanged: (v) => setState(() => light = v),
/// )
/// ```
class MeltSlider extends StatefulWidget {
  /// Creates a slider. Without [onChanged] it cannot be used.
  const MeltSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.format,
    this.showValue = true,
    this.size = MeltSize.md,
    this.color = const Color(0xFF2F87FF),
    this.trackColor,
    this.haptics = true,
  }) : assert(min < max),
       assert(value >= min && value <= max),
       assert(divisions == null || divisions > 0);

  /// Where the thumb is, from [min] to [max].
  final double value;

  /// Called with each new value while the thumb moves.
  final ValueChanged<double>? onChanged;

  /// Called with the last value when the thumb is let go.
  final ValueChanged<double>? onChangeEnd;

  /// The value at the start.
  final double min;

  /// The value at the end.
  final double max;

  /// How many steps there are between [min] and [max]. Without it every value can
  /// be picked.
  final int? divisions;

  /// What it sets, for screen readers.
  final String? label;

  /// Writes out a value, for the drop and for screen readers. A percentage by
  /// default.
  final String Function(double value)? format;

  /// Whether the value rises out of the thumb while it is held. It needs room
  /// above the slider, about as much as the slider is high.
  final bool showValue;

  /// Height of the slider, with the room a finger needs.
  final MeltSize size;

  /// Colours the track up to the thumb, and the drop.
  final Color color;

  /// Colours the rest of the track.
  final Color? trackColor;

  /// Whether the ends and the steps are felt as well as seen.
  final bool haptics;

  @override
  State<MeltSlider> createState() => _MeltSliderState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DoubleProperty('value', value))
      ..add(DoubleProperty('min', min))
      ..add(DoubleProperty('max', max))
      ..add(IntProperty('divisions', divisions, defaultValue: null))
      ..add(FlagProperty('enabled', value: onChanged != null, ifFalse: 'disabled'));
  }
}

class _MeltSliderState extends State<MeltSlider> with SingleTickerProviderStateMixin {
  static const _glide = MeltSpringSpec(19, 0.86);

  late final MeltMotion _motion = MeltMotion(vsync: this, onStep: _follow);
  late final MeltSpring _pos = _motion.spring(_share(widget.value), _glide);
  late final MeltSpring _hold = _motion.spring(0, const MeltSpringSpec(22, 0.6));
  late final MeltSpring _rise = _motion.spring(0, Springs.join);

  /// Where the drop hangs: it comes after the thumb.
  late final MeltSpring _swing = _motion.spring(
    _share(widget.value),
    const MeltSpringSpec(20, 0.5),
  );

  bool _focused = false;
  bool _held = false;
  double _raw = 0;
  double _width = 1;
  double? _last;

  double get _h => widget.size.height;
  double get _thumbWidth => _h * 0.74;
  double get _travel => math.max(_width - _thumbWidth, 1);
  bool get _enabled => widget.onChanged != null;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  double _share(double value) => (value - widget.min) / (widget.max - widget.min);

  double _snap(double share) {
    final n = widget.divisions;
    final s = share.clamp(0.0, 1.0);
    return n == null ? s : (s * n).round() / n;
  }

  double _valueAt(double share) => widget.min + (widget.max - widget.min) * share;

  String _say(double value) => widget.format?.call(value) ?? '${(_share(value) * 100).round()}%';

  /// One step for the keyboard and for screen readers.
  double get _step => 1 / (widget.divisions ?? 20);

  void _follow(double dt) => _swing.target = _pos.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(MeltSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && _held) _release();
    final at = _share(widget.value);
    if (!_held && at != _pos.target) _motion.to(_pos, at, _glide);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _press() {
    _held = true;
    _last = null;
    _motion
      ..to(_hold, 1)
      ..to(_rise, widget.showValue ? 1 : 0, Springs.join);
  }

  /// Takes the thumb to [share], and tells when that is another value.
  void _take(double share, MeltSpringSpec spec) {
    final to = _snap(share);
    final n = widget.divisions;
    // Between two steps it leans towards the finger, and holds on.
    final lean = n == null ? 0.0 : (share.clamp(0.0, 1.0) - to) * 0.34;
    _motion.to(_pos, to + lean, n == null ? spec : const MeltSpringSpec(30, 0.62));
    final before = _last ?? _share(widget.value);
    if ((to - before).abs() < 1e-9) return;
    _last = to;
    if (widget.haptics && (n != null || to == 0 || to == 1)) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onChanged?.call(_valueAt(to));
  }

  void _release() {
    _held = false;
    final to = _last ?? _share(widget.value);
    _motion
      ..to(_hold, 0)
      ..to(_rise, 0, const MeltSpringSpec(15))
      ..to(_pos, to, _glide);
  }

  void _finish() {
    if (!_held) return;
    final to = _last ?? _share(widget.value);
    _release();
    widget.onChangeEnd?.call(_valueAt(to));
  }

  double _shareAt(double x) => ((_rtl ? _width - x : x) - _thumbWidth / 2) / _travel;

  void _start(DragStartDetails d) {
    if (!_held) _press();
    final at = _shareAt(d.localPosition.dx);
    // Held by the thumb it stays under the same part of the finger.
    final onThumb = (at - _pos.value).abs() * _travel < _thumbWidth * 0.75;
    _raw = onThumb ? _pos.value : at;
    _take(_raw, onThumb ? Springs.drag : _glide);
  }

  void _update(DragUpdateDetails d) {
    if (!_held) return;
    _raw += d.primaryDelta! * (_rtl ? -1 : 1) / _travel;
    _take(_raw, Springs.drag);
  }

  /// Moves by keyboard or screen reader.
  void _nudge(double by) {
    if (!_enabled) return;
    _last = null;
    final to = _snap(_share(widget.value) + by);
    if (to == _share(widget.value)) return;
    _motion.kick(_hold, 5);
    _motion.to(_pos, to, _glide);
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
    widget.onChanged!(_valueAt(to));
    widget.onChangeEnd?.call(_valueAt(to));
  }

  double _x(double share, double width) {
    final x = _thumbWidth / 2 + (width - _thumbWidth) * share;
    return _rtl ? width - x : x;
  }

  Rect _drop(Size size, double text) {
    final up = _rise.value;
    final tall = _h * 0.62;
    final wide = math.max(text + _h * 0.44, tall);
    final grown = smooth(0, 0.8, up) * 0.55 + 0.45 * up;
    // It bends away at the ends rather than leaving the slider.
    final x = _x(_swing.value, size.width);
    final inside = size.width > wide ? x.clamp(wide / 2 - 6, size.width - wide / 2 + 6) : x;
    return Rect.fromCenter(
      center: Offset(inside, size.height / 2 - _h * 0.96 * up),
      width: math.max(wide * grown, 0),
      height: math.max(tall * grown, 0),
    );
  }

  MeltFrame _frame(Size size, ThumbGlass glass, double text) {
    final hold = _hold.value;
    final speed = (_pos.velocity * (size.width - _thumbWidth) / 1400).clamp(-0.28, 0.28).abs();
    final grow = 1 + 0.2 * hold;
    final up = _rise.value;
    return MeltFrame(
      body: Rect.fromCenter(
        center: Offset(_x(_pos.value, size.width), size.height / 2),
        width: _thumbWidth * grow * (1 + speed),
        height: _h * 0.5 * grow * (1 - speed * 0.5),
      ),
      radius: _h,
      drops: [
        if (up > 0.01)
          MeltDrop(_drop(size, text).center, _drop(size, text).size, tint: widget.color),
      ],
      // The neck holds while the drop rises and thins out at the top.
      melt: _h * 0.5 * smooth(0, 0.2, up) * (1 - 0.55 * smooth(0.5, 1, up)),
      material: glass.at(hold),
      opacity: _enabled ? 1 : 0.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MeltTheme.brightnessOf(context);
    final track =
        widget.trackColor ??
        (brightness == Brightness.dark ? const Color(0x3DFFFFFF) : const Color(0x24101828));
    final glass = ThumbGlass(brightness, _h * 0.5);
    final said = _say(widget.value);
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: widget.size.fontSize * 0.94,
      fontWeight: FontWeight.w700,
      height: 1.1,
      letterSpacing: 0,
      color: readableOn(widget.color),
      decoration: TextDecoration.none,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final text = widget.showValue ? measureLabel(context, said, style) : 0.0;
    final share = _share(widget.value);
    String next(double by) => _say(_valueAt(_snap(share + by)));

    return Semantics(
      container: true,
      slider: true,
      enabled: _enabled,
      label: widget.label,
      value: said,
      increasedValue: _enabled ? next(_step) : null,
      decreasedValue: _enabled ? next(-_step) : null,
      onIncrease: _enabled ? () => _nudge(_step) : null,
      onDecrease: _enabled ? () => _nudge(-_step) : null,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        shortcuts: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): _NudgeIntent(_rtl ? -1 : 1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): _NudgeIntent(_rtl ? 1 : -1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): const _NudgeIntent(1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): const _NudgeIntent(-1),
          const SingleActivator(LogicalKeyboardKey.home): const _NudgeIntent(
            double.negativeInfinity,
          ),
          const SingleActivator(LogicalKeyboardKey.end): const _NudgeIntent(double.infinity),
        },
        actions: {
          _NudgeIntent: CallbackAction<_NudgeIntent>(
            onInvoke: (i) {
              _nudge(i.steps.isInfinite ? i.steps.sign : i.steps * _step);
              return null;
            },
          ),
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            _width = constraints.hasBoundedWidth ? constraints.maxWidth : 240;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onTapDown: _enabled ? (_) => _press() : null,
              onTapUp: _enabled
                  ? (d) {
                      _take(_shareAt(d.localPosition.dx), _glide);
                      _finish();
                    }
                  : null,
              onTapCancel: _enabled ? _release : null,
              onHorizontalDragStart: _enabled ? _start : null,
              onHorizontalDragUpdate: _enabled ? _update : null,
              onHorizontalDragEnd: _enabled ? (_) => _finish() : null,
              onHorizontalDragCancel: _enabled ? _release : null,
              child: FocusRing(
                visible: _focused,
                radius: _h * 0.3,
                child: RepaintBoundary(
                  child: SizedBox(
                    width: _width,
                    height: _h,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _SliderTrack(
                              this,
                              track: track,
                              fill: widget.color,
                              divisions: widget.divisions,
                              shown: _enabled ? 1 : 0.5,
                              rtl: _rtl,
                              repaint: _motion,
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: MeltSurface(
                            repaint: _motion,
                            frame: (size) => _frame(size, glass, text),
                          ),
                        ),
                        if (widget.showValue)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ExcludeSemantics(
                                child: CustomPaint(
                                  painter: _ValuePainter(
                                    this,
                                    text: said,
                                    style: style,
                                    width: text,
                                    direction: Directionality.of(context),
                                    scaler: MediaQuery.textScalerOf(context),
                                    repaint: _motion,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NudgeIntent extends Intent {
  const _NudgeIntent(this.steps);

  final double steps;
}

class _SliderTrack extends CustomPainter {
  _SliderTrack(
    this.state, {
    required this.track,
    required this.fill,
    required this.divisions,
    required this.shown,
    required this.rtl,
    required super.repaint,
  });

  final _MeltSliderState state;
  final Color track;
  final Color fill;
  final int? divisions;
  final double shown;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final h = state._h;
    // Held, the line swells so that there is something for the lens to bend.
    final thick = h * (0.15 + 0.05 * state._hold.value);
    final at = state._x(state._pos.value, size.width).clamp(0.0, size.width);
    final y = size.height / 2;
    final all = Rect.fromLTRB(0, y - thick / 2, size.width, y + thick / 2);
    final round = Radius.circular(thick / 2);
    Color dim(Color c) => c.withValues(alpha: c.a * shown);
    final whole = RRect.fromRectAndRadius(all, round);
    canvas
      ..save()
      ..clipRRect(whole)
      ..drawRect(
        rtl
            ? Rect.fromLTRB(0, all.top, at, all.bottom)
            : Rect.fromLTRB(at, all.top, size.width, all.bottom),
        Paint()..color = dim(track),
      )
      ..drawRect(
        rtl
            ? Rect.fromLTRB(at, all.top, size.width, all.bottom)
            : Rect.fromLTRB(0, all.top, at, all.bottom),
        Paint()..color = dim(fill),
      )
      ..restore();
    final n = divisions;
    if (n == null || n > 24) return;
    for (var i = 0; i <= n; i++) {
      final x = state._x(i / n, size.width);
      final passed = rtl ? x > at : x < at;
      canvas.drawCircle(
        Offset(x, y),
        thick * 0.2,
        Paint()
          ..color = passed
              ? readableOn(fill).withValues(alpha: 0.7 * shown)
              : dim(track.withValues(alpha: math.min(track.a * 2.4, 1))),
      );
    }
  }

  @override
  bool shouldRepaint(_SliderTrack old) => true;
}

/// The value inside the drop, as large as the drop has grown.
class _ValuePainter extends CustomPainter {
  _ValuePainter(
    this.state, {
    required this.text,
    required this.style,
    required this.width,
    required this.direction,
    required this.scaler,
    required super.repaint,
  });

  final _MeltSliderState state;
  final String text;
  final TextStyle style;
  final double width;
  final TextDirection direction;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final up = state._rise.value;
    final shown = smooth(0.35, 0.85, up);
    if (shown <= 0.01) return;
    final drop = state._drop(size, width);
    final scale = drop.height / (state._h * 0.62);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: style.color!.withValues(alpha: shown)),
      ),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    canvas
      ..save()
      ..translate(drop.center.dx, drop.center.dy)
      ..scale(math.min(scale, drop.height / (painter.height + 4)));
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_ValuePainter old) => true;
}
