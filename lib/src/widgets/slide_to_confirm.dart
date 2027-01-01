import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/stage.dart';
import '../engine/surface.dart';
import '../engine/touch.dart';
import 'common.dart';

enum _Phase { idle, pending, success }

/// A track with a glass thumb. Dragging the thumb to the end runs one
/// deliberate action; letting go early lets it spring back.
///
/// Held, the thumb turns to clear glass and bends the label it passes. The fill
/// trails behind it on a neck that thins with speed, and the track swells
/// around it like a membrane. Confirmed, the track draws in to a ring around
/// the thumb while [onConfirm] runs.
///
/// ```dart
/// MeltSlideToConfirm(
///   label: r'Slide to send $240',
///   pendingLabel: 'Sending',
///   successLabel: 'Sent',
///   onConfirm: () => bank.send(),
/// )
/// ```
class MeltSlideToConfirm extends StatefulWidget {
  /// Creates a slide to confirm. It fills the width it is given.
  const MeltSlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirm,
    this.onError,
    this.pendingLabel,
    this.successLabel,
    this.errorLabel,
    this.color = const Color(0xFF2F87FF),
    this.successColor,
    this.trackColor,
    this.size = MeltSize.lg,
    this.threshold = 0.9,
    this.resetAfter,
    this.sweep,
    this.hint = true,
    this.enabled = true,
    this.haptics = true,
    this.focusNode,
    this.autofocus = false,
  }) : assert(threshold > 0 && threshold <= 1);

  /// The instruction in the track. Also the accessible name.
  final String label;

  /// Runs once the thumb reaches the end. The control stays pending until the
  /// future completes.
  final FutureOr<void> Function() onConfirm;

  /// Called with what [onConfirm] threw. Without it the error is reported
  /// through [FlutterError.reportError].
  final void Function(Object error, StackTrace stack)? onError;

  /// Shown beside the spinner while [onConfirm] runs.
  final String? pendingLabel;

  /// Shown beside the check once it is done.
  final String? successLabel;

  /// Replaces [label] after a failure, until the next slide.
  final String? errorLabel;

  /// Colour of the fill the thumb pulls behind it.
  final Color color;

  /// Colour of the thumb after a success. Defaults to [color].
  final Color? successColor;

  /// Colour of the track. The label picks light or dark to read on it.
  final Color? trackColor;

  /// Height of the track.
  final MeltSize size;

  /// Share of the track to pass before letting go confirms.
  final double threshold;

  /// How long a success stays before the track opens again. By default it
  /// stays for good.
  final Duration? resetAfter;

  /// Turns the page once [onConfirm] is done. The page leans in towards the
  /// thumb as it is pulled, waits with it, and a wave carries the next one in.
  /// Needs a [MeltStage] above the page.
  final MeltSweep? sweep;

  /// Nudges the thumb and lights the label every few seconds until it has been
  /// touched. Off with reduced motion.
  final bool hint;

  /// Whether the thumb can be moved.
  final bool enabled;

  /// Whether the slide is felt as well as seen.
  final bool haptics;

  /// Controls the keyboard focus.
  final FocusNode? focusNode;

  /// Whether to take the focus when first shown.
  final bool autofocus;

  @override
  State<MeltSlideToConfirm> createState() => MeltSlideToConfirmState();
}

/// The state of a [MeltSlideToConfirm]. Use a [GlobalKey] to call [reset].
class MeltSlideToConfirmState extends State<MeltSlideToConfirm> with TickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this, onStep: _follow)..addListener(_leanPage);

  /// The thumb's way along the track, 0 to 1.
  late final MeltSpring _pos = _motion.spring(0, Springs.home);

  /// The fill's end, a moment behind the thumb.
  late final MeltTouch _touch = MeltTouch(_motion);
  late final MeltSpring _tail = _motion.spring(0, const MeltSpringSpec(17, 0.8));
  late final MeltSpring _hold = _motion.spring(0, const MeltSpringSpec(18, 0.62));
  late final MeltSpring _membrane = _motion.spring(0, const MeltSpringSpec(24, 0.34));
  late final MeltSpring _draw = _motion.spring(0, const MeltSpringSpec(13));
  late final MeltSpring _spin = _motion.spring(0, Springs.calm);
  late final MeltSpring _done = _motion.spring(0, Springs.light);
  late final MeltSpring _check = _motion.spring(0, const MeltSpringSpec(11));
  late final MeltSpring _swell = _motion.spring(0, Springs.wobble);
  late final MeltSpring _shake = _motion.spring(0, const MeltSpringSpec(26, 0.16));

  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  _Phase _phase = _Phase.idle;
  bool _failed = false;
  bool _dragging = false;
  bool _touched = false;
  bool _focused = false;
  bool _ticked = false;
  double _travel = 1;
  double _raw = 0;
  double _statusWidth = 0;
  int _run = 0;
  Timer? _hintTimer;
  Timer? _resetTimer;
  Timer? _spinTimer;

  double get _h => widget.size.height;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;
  bool get _free => widget.enabled && _phase == _Phase.idle;
  String get _instruction => _failed ? widget.errorLabel ?? widget.label : widget.label;
  String get _status => switch (_phase) {
    _Phase.idle => _lastStatus,
    _Phase.pending => widget.pendingLabel ?? '',
    _Phase.success => widget.successLabel ?? '',
  };

  // What the ring still says while the track opens again.
  String _lastStatus = '';

  TextStyle _style(Color color) => DefaultTextStyle.of(context).style.copyWith(
    fontSize: widget.size.fontSize,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
    color: color,
    decoration: TextDecoration.none,
  );

  void _follow(double dt) => _tail.target = _pos.value;

  final GlobalKey _body = GlobalKey();
  MeltStageState? _stage;

  /// Where the thumb is on the screen.
  Rect? get _place {
    final box = _body.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final shape = _SlideShape(this, box.size.width, _h);
    final x = _rtl ? box.size.width - shape.center : shape.center;
    return Rect.fromCenter(
      center: box.localToGlobal(Offset(x, _h / 2)),
      width: 2 * shape.r,
      height: 2 * shape.r,
    );
  }

  // The page follows the thumb, out and back again.
  void _leanPage() {
    final stage = _stage;
    if (stage == null || widget.sweep == null || _phase == _Phase.success) return;
    final place = _place;
    if (place == null) return;
    if (_phase == _Phase.pending) {
      stage.hold(this, place.center);
    } else if (_draw.value < 0.01) {
      stage.pull(this, place.center, _pos.value);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    _stage = widget.sweep == null ? null : MeltStage.of(context);
    _armHint();
  }

  @override
  void didUpdateWidget(MeltSlideToConfirm oldWidget) {
    super.didUpdateWidget(oldWidget);
    _stage = widget.sweep == null ? null : MeltStage.of(context);
    if (!widget.enabled && _dragging) _cancel();
    if (widget.hint != oldWidget.hint || widget.enabled != oldWidget.enabled) _armHint();
  }

  @override
  void dispose() {
    _stage?.letGo(this);
    _hintTimer?.cancel();
    _resetTimer?.cancel();
    _spinTimer?.cancel();
    _turn.dispose();
    _shimmer.dispose();
    _motion.dispose();
    super.dispose();
  }

  // The thumb answers as soon as it is touched, before it is clear that the
  // finger is going to slide.
  void _feel(Offset at) {
    if (!_free) return;
    _touch
      ..reach = _h * 0.11
      ..press(at);
    _motion.to(_hold, 0.55);
  }

  void _letBe() {
    if (!_touch.isHeld) return;
    _touch.release();
    if (!_dragging) _motion.to(_hold, 0);
  }

  // Between two nudges nothing runs, so a waiting track costs nothing.
  void _armHint() {
    _hintTimer?.cancel();
    if (!widget.hint || _touched || !_free || _motion.reduced) return;
    _hintTimer = Timer(const Duration(milliseconds: 3600), () {
      if (TickerMode.valuesOf(context).enabled && !_dragging) {
        _motion.kick(_pos, 75 / _travel);
        _shimmer.forward(from: 0);
      }
      _armHint();
    });
  }

  void _start(DragStartDetails d) {
    if (!_free) return;
    _hintTimer?.cancel();
    _touched = true;
    _dragging = true;
    _ticked = false;
    if (_failed) setState(() => _failed = false);
    _raw = _pos.value * _travel;
    _motion
      ..to(_hold, 1)
      ..to(_membrane, 1);
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
  }

  void _update(DragUpdateDetails d) {
    if (!_dragging) return;
    _touch.move(d.localPosition);
    _raw += _rtl ? -d.delta.dx : d.delta.dx;
    final x = _raw / _travel;
    // Pushed against the start, the wall gives a little.
    final give = x < 0 ? -0.5 * (1 - 1 / (1 - x * _travel / 24)) * 9 / _travel : x;
    _motion.to(_pos, x < 0 ? -give.abs() : math.min(x, 1), Springs.drag);
    if (!_ticked && x >= widget.threshold) {
      _ticked = true;
      if (widget.haptics) unawaited(HapticFeedback.selectionClick());
    }
    // The end confirms by itself, without waiting for the finger to lift.
    if (x >= 1) _confirm();
  }

  void _end(DragEndDetails d) {
    _touch.release();
    if (!_dragging) return;
    final speed = d.velocity.pixelsPerSecond.dx * (_rtl ? -1 : 1);
    final x = _raw / _travel;
    if (x >= widget.threshold || (x > 0.5 && speed > 600)) {
      _confirm();
    } else {
      _cancel();
    }
  }

  void _cancel() {
    _dragging = false;
    _touch.release();
    _motion
      ..to(_pos, 0, Springs.home)
      ..to(_hold, 0)
      ..to(_membrane, 0);
  }

  void _confirm() {
    if (!_free) return;
    _touched = true;
    unawaited(_work());
  }

  void _stopSpinner() {
    _motion.to(_spin, 0);
    _spinTimer?.cancel();
    _spinTimer = Timer(const Duration(milliseconds: 400), _turn.stop);
  }

  void _measureStatus() {
    _lastStatus = _status;
    _statusWidth = _status.isEmpty
        ? 0
        : measureLabel(context, _status, _style(const Color(0xFF000000))) + _h * 0.24;
  }

  Future<void> _work() async {
    final run = ++_run;
    final view = View.of(context);
    final direction = Directionality.of(context);
    void say(String text) {
      if (text.isNotEmpty) unawaited(SemanticsService.sendAnnouncement(view, text, direction));
    }

    _dragging = false;
    _touch.release();
    if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
    _spinTimer?.cancel();
    setState(() => _phase = _Phase.pending);
    _measureStatus();
    _motion
      ..to(_pos, 1, const MeltSpringSpec(24, 0.8))
      ..to(_hold, 0)
      ..to(_membrane, 0)
      ..to(_draw, 1)
      ..to(_spin, 1);
    if (!_motion.reduced) unawaited(_turn.repeat().orCancel.catchError((_) {}));
    say(_status);
    try {
      await widget.onConfirm();
      if (!mounted || run != _run) return;
      if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
      _stopSpinner();
      setState(() => _phase = _Phase.success);
      _measureStatus();
      _motion
        ..to(_done, 1)
        ..to(_check, 1)
        ..kick(_swell, 24);
      _touch.flash();
      say(_status);
      if (widget.sweep case final sweep?) {
        // The check and its light first, then the page is struck.
        unawaited(
          _stage!.turn(
            this,
            sweep,
            _place ?? Rect.zero,
            beat: Duration(milliseconds: _motion.reduced ? 0 : 380),
          ),
        );
      }
      if (widget.resetAfter case final after?) _resetTimer = Timer(after, reset);
    } catch (error, stack) {
      if (widget.onError case final onError?) {
        onError(error, stack);
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'meltglass',
            context: ErrorDescription('while running a MeltSlideToConfirm action'),
          ),
        );
      }
      if (!mounted || run != _run) return;
      if (widget.haptics) unawaited(HapticFeedback.heavyImpact());
      _failed = true;
      _open();
      _motion.kick(_shake, 170);
      say(_instruction);
    }
  }

  /// Opens the track and sends the thumb home from any state. The result of an
  /// action that is still running is ignored.
  void reset() {
    _run++;
    _failed = false;
    _open();
  }

  void _open() {
    _stage?.letGo(this);
    _resetTimer?.cancel();
    _stopSpinner();
    setState(() {
      _phase = _Phase.idle;
      _dragging = false;
    });
    _motion
      ..to(_draw, 0)
      ..to(_done, 0)
      ..jump(_check, 0)
      ..to(_hold, 0)
      ..to(_membrane, 0)
      ..to(_pos, 0, const MeltSpringSpec(10, 0.78));
    _armHint();
  }

  /// Moves the thumb by keyboard or screen reader.
  void _nudge(double by) {
    if (!_free) return;
    _hintTimer?.cancel();
    _touched = true;
    final next = _pos.target + by;
    if (next >= 0.999) {
      _confirm();
    } else {
      _motion.to(_pos, math.max(next, 0), Springs.home);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MeltTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final rtl = _rtl;
    final h = _h;
    final track = widget.trackColor ?? (dark ? const Color(0x24FFFFFF) : const Color(0x14101828));
    Color inkFor(bool dark) => dark ? const Color(0xFFF4F5F7) : const Color(0xFF15171A);
    final ink = inkFor(dark);
    // A track that covers the page decides for itself what reads on it.
    final darkTrack = track.a > 0.5
        ? readableOn(track.withValues(alpha: 1)).computeLuminance() > 0.5
        : dark;
    final onFill = readableOn(widget.color);
    final won = widget.successColor ?? widget.color;
    final shown = widget.enabled ? 1.0 : 0.45;

    final rest = MeltMaterial.clear(brightness).copyWith(
      tint: darkTrack ? const Color(0x52FFFFFF) : const Color(0xB8FFFFFF),
      solid: const Color(0xFFFFFFFF),
      // At rest it is milk rather than glass.
      mirror: 0,
      shadow: 0.16,
      shadowDrop: 2,
      shadowSoftness: 6,
    );
    final held = rest.copyWith(
      tint: const Color(0x0AFFFFFF),
      bend: h * 0.42,
      bevel: 0.86,
      split: 0.09,
      zoom: 1.12,
      rim: 0.95,
      sheen: 0.24,
      shade: 0.16,
      mirror: 0.2,
      shadow: 0.22,
      shadowDrop: 4,
      shadowSoftness: 9,
    );
    final white = rest.copyWith(tint: const Color(0xF2FFFFFF));
    final full = MeltMaterial.tinted(
      won,
    ).copyWith(mirror: 0, shadow: 0.16, shadowDrop: 2, shadowSoftness: 6);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth ? constraints.maxWidth : 320.0;
        _travel = math.max(width - h, 1);
        final shape = _SlideShape(this, width, h);

        // Only the thumb moves the thumb, with some room for a finger.
        bool onThumb(Offset at) => (rtl ? width - at.dx : at.dx) <= shape.thumb.right + h * 0.35;

        MeltFrame thumb(Size size) {
          final hold = _hold.value;
          final draw = _draw.value.clamp(0.0, 1.0);
          final done = _done.value.clamp(0.0, 1.0);
          // Moving glass is a lens as well, a resting one is milky.
          final moving = (shape.speed / 900).abs().clamp(0.0, 1.0) * (1 - draw);
          final lens = math.max(hold.clamp(0.0, 1.0), moving);
          var material = MeltMaterial.lerp(rest, held, lens);
          material = MeltMaterial.lerp(material, white, smooth(0, 0.5, draw));
          material = MeltMaterial.lerp(material, full, done);
          final box = shape.thumb;
          final body = rtl
              ? Rect.fromLTRB(size.width - box.right, box.top, size.width - box.left, box.bottom)
              : box;
          // The light goes along with the thumb.
          final light = _touch.light(shape.r, middle: body.center);
          return MeltFrame(
            body: body,
            press: light == null
                ? null
                : MeltPress(
                    Offset(body.center.dx, light.center.dy.clamp(h / 2 - shape.r, h / 2 + shape.r)),
                    light.radius,
                    light.amount,
                  ),
            radius: h,
            material: material,
            opacity: shown,
          );
        }

        Widget label(Color color) => Padding(
          padding: EdgeInsetsDirectional.only(start: h * 1.05, end: h * 0.4),
          // A long instruction gets smaller rather than losing its end.
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ControlLabel(_instruction, style: _style(color), textAlign: TextAlign.center),
            ),
          ),
        );

        final content = SizedBox(
          key: _body,
          width: width,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TrackPainter(
                    shape,
                    track.withValues(alpha: track.a * shown),
                    widget.color.withValues(alpha: widget.color.a * shown),
                    rtl,
                    _motion,
                  ),
                ),
              ),
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: _motion,
                  builder: (context, child) => Opacity(
                    opacity: (1 - _draw.value * 2.2).clamp(0.0, 1.0) * shown,
                    child: child,
                  ),
                  child: ExcludeSemantics(
                    child: _Shimmer(light: _shimmer, rtl: rtl, child: label(inkFor(darkTrack))),
                  ),
                ),
              ),
              // The same label again in the colour that reads on the fill.
              Positioned.fill(
                child: ClipPath(
                  clipper: _FillClipper(shape, rtl, _motion),
                  child: ExcludeSemantics(child: label(onFill.withValues(alpha: 0.9 * shown))),
                ),
              ),
              Positioned.fill(
                child: MeltSurface(
                  frame: thumb,
                  repaint: _motion,
                  child: CustomPaint(
                    painter: _ThumbMark(
                      shape: shape,
                      rtl: rtl,
                      repaint: Listenable.merge([_motion, _turn]),
                      glyph: GlyphPainter(
                        turn: _turn,
                        mirrored: rtl,
                        repaint: null,
                        read: () {
                          final lens =
                              _hold.value.clamp(0.0, 1.0) * (1 - _draw.value).clamp(0.0, 1.0);
                          final resting = _phase == _Phase.idle && _draw.value < 0.4;
                          final over = Color.lerp(
                            resting && darkTrack
                                ? const Color(0xFFFFFFFF)
                                : const Color(0xFF15171A),
                            onFill,
                            lens * smooth(0.02, 0.12, _pos.value),
                          )!;
                          final color = Color.lerp(
                            over,
                            readableOn(won),
                            _done.value.clamp(0.0, 1.0),
                          )!;
                          return Glyph(
                            color: color.withValues(alpha: shown),
                            shaft: 0,
                            // Over the label the mark steps aside: the lens shows the words.
                            arrow:
                                (1 -
                                    math.max(_spin.value, math.max(_done.value, _check.value)) *
                                        1.6) *
                                (1 - lens * smooth(0.08, 0.2, _pos.value)),
                            spinner: _spin.value,
                            check: _check.value,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _motion,
                builder: (context, child) {
                  final at = shape.ring.right + h * 0.24;
                  return PositionedDirectional(
                    start: at,
                    top: 0,
                    bottom: 0,
                    child: Opacity(opacity: smooth(0.72, 1, _draw.value) * shown, child: child),
                  );
                },
                child: ExcludeSemantics(
                  child: Center(child: ControlLabel(_lastStatus, style: _style(ink))),
                ),
              ),
            ],
          ),
        );

        return Semantics(
          container: true,
          slider: true,
          enabled: _free,
          label: _instruction,
          value: switch (_phase) {
            _Phase.idle => '${(_pos.target.clamp(0.0, 1.0) * 100).round()}%',
            _ => _status,
          },
          increasedValue: _free ? '${((_pos.target + 0.1).clamp(0.0, 1.0) * 100).round()}%' : null,
          decreasedValue: _free ? '${((_pos.target - 0.1).clamp(0.0, 1.0) * 100).round()}%' : null,
          onIncrease: _free ? () => _nudge(0.1) : null,
          onDecrease: _free ? () => _nudge(-0.1) : null,
          child: FocusableActionDetector(
            enabled: widget.enabled,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            mouseCursor: _free ? SystemMouseCursors.grab : SystemMouseCursors.basic,
            onShowFocusHighlight: (on) => setState(() => _focused = on),
            shortcuts: {
              const SingleActivator(LogicalKeyboardKey.arrowRight): _NudgeIntent(rtl ? -0.1 : 0.1),
              const SingleActivator(LogicalKeyboardKey.arrowLeft): _NudgeIntent(rtl ? 0.1 : -0.1),
              const SingleActivator(LogicalKeyboardKey.pageUp): const _NudgeIntent(0.2),
              const SingleActivator(LogicalKeyboardKey.pageDown): const _NudgeIntent(-0.2),
              const SingleActivator(LogicalKeyboardKey.home): const _NudgeIntent(-1),
              const SingleActivator(LogicalKeyboardKey.end): const _NudgeIntent(1),
            },
            actions: {
              _NudgeIntent: CallbackAction<_NudgeIntent>(
                onInvoke: (i) {
                  _nudge(i.by);
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragDown: (d) {
                if (onThumb(d.localPosition)) _feel(d.localPosition);
              },
              onHorizontalDragStart: (d) {
                if (onThumb(d.localPosition)) _start(d);
              },
              onHorizontalDragUpdate: _update,
              onHorizontalDragEnd: _end,
              onHorizontalDragCancel: () => _dragging ? _cancel() : _letBe(),
              child: FocusRing(
                visible: _focused,
                radius: h / 2,
                child: RepaintBoundary(
                  child: ListenableBuilder(
                    listenable: _motion,
                    builder: (context, child) =>
                        Transform.translate(offset: Offset(_shake.value, 0), child: child),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(EnumProperty('phase', _phase))
      ..add(DoubleProperty('position', _pos.value));
  }
}

class _NudgeIntent extends Intent {
  const _NudgeIntent(this.by);

  final double by;
}

/// Where the track, the fill and the thumb are on this frame, left to right.
class _SlideShape {
  _SlideShape(this.s, this.width, this.h);

  final MeltSlideToConfirmState s;
  final double width;
  final double h;

  double get inset => h * 0.075;
  double get r => h / 2 - inset;
  double get draw => s._draw.value;
  double get speed => s._pos.velocity * (width - h);

  /// The track: the whole width, or a ring beside its label once drawn in.
  Rect get ring {
    final group = h + s._statusWidth;
    final start = math.max((width - group) / 2, 0.0);
    return Rect.fromLTRB(mix(0, start, draw), 0, mix(width, start + h, draw), h);
  }

  double get center {
    // Measured from the track's end, so that the thumb stays inside while the
    // track draws in around it.
    final left = (1 - s._pos.value) * (width - h) * (1 - draw);
    return ring.right - h / 2 - left;
  }

  Rect get thumb {
    final v = (speed.abs() / 2600).clamp(0.0, 1.0);
    final grow = 1 + 0.13 * s._hold.value + 0.05 * s._swell.value;
    // Flying home it flattens against the wall instead of passing through it.
    final past = math.max(-s._pos.value * (width - h), 0.0);
    final squash = s._dragging ? 0.0 : math.min(past / h * 1.2, 0.22);
    final x = s._dragging ? center : math.max(center, h / 2 - r * squash);
    return Rect.fromCenter(
      // Pulled up or down, it gives a little.
      center: Offset(x, h / 2 + s._touch.pull.dy * (1 - draw.clamp(0.0, 1.0))),
      width: 2 * r * grow * (1 + 0.22 * v) * (1 - squash),
      height: 2 * r * grow * (1 - 0.12 * v) * (1 + 0.5 * squash),
    );
  }

  double get _bell => h * 0.05 * s._membrane.value * (1 - draw).clamp(0.0, 1.0);

  /// How far the track's edge is pushed out at [x].
  double _swellAt(double x) {
    final reach = r * 1.5 * (1 + math.min(speed.abs() / 1800, 1) * 0.7);
    final d = (x - center) / reach;
    return _bell * math.exp(-d * d);
  }

  Path _pill(double from, double to, double half, double Function(double x) extra) {
    final mid = h / 2;
    final a = from + half;
    final b = math.max(to - half, a);
    final path = Path()..moveTo(a, mid - half - extra(a));
    final steps = math.max(((b - a) / 2).ceil(), 1);
    for (var i = 1; i <= steps; i++) {
      final x = mix(a, b, i / steps);
      path.lineTo(x, mid - half - extra(x));
    }
    // Each cap is half an ellipse as tall as the edge is there.
    path.arcToPoint(
      Offset(b, mid + half + extra(b)),
      radius: Radius.elliptical(half + extra(b) * 0.6, half + extra(b)),
    );
    for (var i = steps - 1; i >= 0; i--) {
      final x = mix(a, b, i / steps);
      path.lineTo(x, mid + half + extra(x));
    }
    path.arcToPoint(
      Offset(a, mid - half - extra(a)),
      radius: Radius.elliptical(half + extra(a) * 0.6, half + extra(a)),
    );
    return path..close();
  }

  Path get track => _pill(ring.left, ring.right, h / 2, _swellAt);

  /// The fill and the neck that ties it to the thumb.
  Path? get fill {
    final thumbX = center;
    final left = ring.left + inset;
    if (thumbX - left - r < 1.5 && draw < 0.01) return null;
    final tail = math.min(s._tail.value * (width - h) + h / 2, thumbX);
    final end = mix(tail, thumbX, draw.clamp(0.0, 1.0));
    final gap = thumbX - end;
    final pinch = math.min(gap / (r * 2.2), 0.74) * r;
    return _pill(left, thumbX + r, r, (x) {
      // Thinnest halfway between the fill's own end and the thumb.
      final t = gap < 0.5 ? 0.0 : ((x - (end - r * 0.4)) / (gap + r * 0.8)).clamp(0.0, 1.0);
      final neck = math.sin(t * math.pi);
      return _swellAt(x) * 0.8 - pinch * neck * neck;
    });
  }
}

Path _mirror(Path path, double width, bool rtl) => rtl
    ? path.transform((Matrix4.diagonal3Values(-1, 1, 1)..setTranslationRaw(width, 0, 0)).storage)
    : path;

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.shape, this.track, this.fill, this.rtl, Listenable repaint)
    : super(repaint: repaint);

  final _SlideShape shape;
  final Color track;
  final Color fill;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_mirror(shape.track, size.width, rtl), Paint()..color = track);
    final path = shape.fill;
    if (path == null) return;
    final travelled = smooth(1.5, 9, shape.center - shape.ring.left - shape.h / 2);
    final strength = math.max(travelled, shape.draw.clamp(0.0, 1.0));
    canvas.drawPath(
      _mirror(path, size.width, rtl),
      Paint()..color = fill.withValues(alpha: fill.a * strength),
    );
  }

  @override
  bool shouldRepaint(_TrackPainter old) => true;
}

class _FillClipper extends CustomClipper<Path> {
  _FillClipper(this.shape, this.rtl, Listenable reclip) : super(reclip: reclip);

  final _SlideShape shape;
  final bool rtl;

  @override
  Path getClip(Size size) {
    if (shape.draw > 0.5) return Path();
    final path = shape.fill;
    return path == null ? Path() : _mirror(path, size.width, rtl);
  }

  @override
  bool shouldReclip(_FillClipper old) => true;
}

/// Paints the thumb's mark where the thumb is.
class _ThumbMark extends CustomPainter {
  _ThumbMark({required this.shape, required this.rtl, required this.glyph, required super.repaint});

  final _SlideShape shape;
  final bool rtl;
  final GlyphPainter glyph;

  @override
  void paint(Canvas canvas, Size size) {
    final side = shape.h * 0.4;
    final at = shape.thumb.center;
    canvas
      ..save()
      ..translate((rtl ? size.width - at.dx : at.dx) - side / 2, at.dy - side / 2);
    glyph.paint(canvas, Size.square(side));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbMark old) => true;
}

/// A band of light that crosses the label once.
class _Shimmer extends StatelessWidget {
  // Still 4.5:1 on a bright track.
  static const _rest = Color(0xBFFFFFFF);

  const _Shimmer({required this.light, required this.rtl, required this.child});

  final Animation<double> light;
  final bool rtl;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: light,
    child: child,
    builder: (context, child) {
      final t = light.value;
      final idle = t == 0 || t == 1;
      final at = mix(-0.3, 1.3, rtl ? 1 - t : t);
      return ShaderMask(
        // The label rests a little dimmed; the band lets all of it through.
        blendMode: BlendMode.modulate,
        shaderCallback: (rect) => LinearGradient(
          colors: idle ? const [_rest, _rest] : const [_rest, Color(0xFFFFFFFF), _rest],
          stops: idle ? null : [(at - 0.25).clamp(0, 1), at.clamp(0, 1), (at + 0.25).clamp(0, 1)],
        ).createShader(rect),
        child: child,
      );
    },
  );
}
