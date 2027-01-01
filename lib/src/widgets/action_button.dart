import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/stage.dart';
import '../engine/surface.dart';
import '../engine/touch.dart';
import 'common.dart';

/// Where a [MeltActionButton] is in its work.
enum MeltActionState {
  /// Waiting for a press. The arrow floats beside the body as a droplet.
  idle,

  /// The action is running. Body and droplet are one.
  pending,

  /// The action is done.
  success,

  /// The action failed. The droplet is out again and a press tries again.
  error,
}

/// A button for one asynchronous action.
///
/// At rest its arrow floats beside it as a droplet of the same glass. A press
/// pulls the droplet in, it melts into the body, and the one body carries the
/// work: a spinner while [onAction] runs, then a check. If the action throws,
/// the droplet splits off again.
///
/// ```dart
/// MeltActionButton(
///   label: 'Deploy',
///   pendingLabel: 'Deploying',
///   successLabel: 'Deployed',
///   color: const Color(0xFF0A6CFF),
///   onAction: () => api.deploy(),
/// )
/// ```
class MeltActionButton extends StatefulWidget {
  /// Creates an action button.
  const MeltActionButton({
    super.key,
    required this.label,
    required this.onAction,
    this.onError,
    this.pendingLabel,
    this.successLabel,
    this.errorLabel,
    this.color,
    this.successColor,
    this.foreground,
    this.material,
    this.icon,
    this.size = MeltSize.md,
    this.resetAfter,
    this.enabled = true,
    this.haptics = true,
    this.sweep,
    this.focusNode,
    this.autofocus = false,
  });

  /// What the button does. Also its accessible name.
  final String label;

  /// Runs on a press. The button stays pending until the future completes.
  final FutureOr<void> Function() onAction;

  /// Called with what [onAction] threw. Without it the error is reported
  /// through [FlutterError.reportError].
  final void Function(Object error, StackTrace stack)? onError;

  /// Shown while the action runs. Defaults to [label].
  final String? pendingLabel;

  /// Shown once it is done. Defaults to [label].
  final String? successLabel;

  /// Shown after a failure, until the next press. Defaults to [label].
  final String? errorLabel;

  /// Colours the glass. Without it the glass is clear.
  final Color? color;

  /// The colour the glass turns to on a success.
  final Color? successColor;

  /// Colour of the label and the mark. Chosen for contrast by default, and always on
  /// [successColor].
  final Color? foreground;

  /// Replaces the glass itself. Wins over [color].
  final MeltMaterial? material;

  /// The droplet's mark at rest, in place of the arrow.
  final Widget? icon;

  /// Height of the button.
  final MeltSize size;

  /// How long a success stays before the button is ready again. By default it
  /// stays for good.
  final Duration? resetAfter;

  /// Turns the page once [onAction] is done: the page leans in towards the
  /// button while it runs, and a wave carries the next one in. Needs a
  /// [MeltStage] above the page.
  final MeltSweep? sweep;

  /// Whether the button can be pressed.
  final bool enabled;

  /// Whether presses and results are felt as well as seen.
  final bool haptics;

  /// Controls the keyboard focus.
  final FocusNode? focusNode;

  /// Whether to take the focus when first shown.
  final bool autofocus;

  @override
  State<MeltActionButton> createState() => MeltActionButtonState();
}

/// The state of a [MeltActionButton]. Use a [GlobalKey] to call [reset].
class MeltActionButtonState extends State<MeltActionButton> with TickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltTouch _touch = MeltTouch(_motion);
  late final MeltSpring _merge = _motion.spring(0, Springs.part);
  late final MeltSpring _label = _motion.spring(0, Springs.fit);
  late final MeltSpring _swell = _motion.spring(0, Springs.wobble);
  late final MeltSpring _done = _motion.spring(0, Springs.calm);
  late final MeltSpring _spin = _motion.spring(0, Springs.calm);
  late final MeltSpring _check = _motion.spring(0, const MeltSpringSpec(11));
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  MeltActionState _state = MeltActionState.idle;
  bool _byDrop = false;
  bool _focused = false;
  bool _measured = false;
  int _run = 0;
  Timer? _resetTimer;
  Timer? _spinTimer;

  MeltStageState? _stage;

  /// The button on the screen.
  Rect get _place {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Where the button is in its work.
  MeltActionState get state => _state;

  bool get _merged => _state == MeltActionState.pending || _state == MeltActionState.success;

  String get _text => switch (_state) {
    MeltActionState.idle => widget.label,
    MeltActionState.pending => widget.pendingLabel ?? widget.label,
    MeltActionState.success => widget.successLabel ?? widget.label,
    MeltActionState.error => widget.errorLabel ?? widget.label,
  };

  TextStyle _style(Color color) => DefaultTextStyle.of(context).style.copyWith(
    fontSize: widget.size.fontSize,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
    color: color,
    decoration: TextDecoration.none,
  );

  /// Returns to idle from any state: the droplet splits off again. The result
  /// of an action that is still running is ignored.
  void reset() {
    _run++;
    _stage?.letGo(this);
    _go(MeltActionState.idle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    _stage = widget.sweep == null ? null : MeltStage.of(context);
    _fit();
  }

  @override
  void didUpdateWidget(MeltActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _stage = widget.sweep == null ? null : MeltStage.of(context);
    _fit();
  }

  @override
  void dispose() {
    _stage?.letGo(this);
    _resetTimer?.cancel();
    _spinTimer?.cancel();
    _turn.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _fit() {
    final width = measureLabel(context, _text, _style(const Color(0xFF000000)));
    if (!_measured) {
      _measured = true;
      _label
        ..value = width
        ..target = width;
    } else if (width != _label.target) {
      _motion.to(_label, width);
    }
  }

  void _go(MeltActionState next) {
    _resetTimer?.cancel();
    _spinTimer?.cancel();
    final wasMerged = _merged;
    setState(() => _state = next);
    _fit();
    final merged = _merged;
    _motion
      ..to(_merge, merged ? 1 : 0, merged ? Springs.join : Springs.part)
      ..to(_spin, next == MeltActionState.pending ? 1 : 0)
      ..to(_done, next == MeltActionState.success ? 1 : 0);
    if (next == MeltActionState.success) {
      _motion.to(_check, 1);
    } else {
      _motion.jump(_check, 0);
    }
    if (next == MeltActionState.pending) {
      if (!_motion.reduced) _turn.repeat();
    } else {
      // The spinner fades on for a moment.
      _spinTimer = Timer(const Duration(milliseconds: 400), _turn.stop);
    }
    if (!wasMerged && !merged) _motion.kick(_swell, 9);
    if (next == MeltActionState.success) {
      _motion.kick(_swell, 24);
      _touch.flash();
      final after = widget.resetAfter;
      if (after != null) {
        _resetTimer = Timer(after, reset);
      }
    }
  }

  Future<void> _start() async {
    if (!widget.enabled || _merged) return;
    final run = ++_run;
    final view = View.of(context);
    final direction = Directionality.of(context);
    void say(String text) => SemanticsService.sendAnnouncement(view, text, direction);
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    _go(MeltActionState.pending);
    _stage?.hold(this, _place.center);
    if (widget.pendingLabel != null) say(_text);
    try {
      await widget.onAction();
      if (!mounted || run != _run) return;
      if (widget.haptics) unawaited(HapticFeedback.mediumImpact());
      _go(MeltActionState.success);
      if (widget.successLabel != null) say(_text);
      if (widget.sweep case final sweep?) {
        // The check and its light first, then the page is struck.
        unawaited(
          _stage!.turn(
            this,
            sweep,
            _place,
            beat: Duration(milliseconds: _motion.reduced ? 0 : 380),
          ),
        );
      }
    } catch (error, stack) {
      if (widget.onError case final onError?) {
        onError(error, stack);
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'meltglass',
            context: ErrorDescription('while running a MeltActionButton action'),
          ),
        );
      }
      if (!mounted || run != _run) return;
      if (widget.haptics) unawaited(HapticFeedback.heavyImpact());
      _stage?.letGo(this);
      _go(MeltActionState.error);
      say(_text);
    }
  }

  void _down() {
    final at = _touch.from!.dx;
    final size = laidOutSize(context);
    final edge = size.width - size.height * 1.08;
    _byDrop = Directionality.of(context) == TextDirection.rtl ? at < size.width - edge : at > edge;
    _touch.reach = 4 + widget.size.height * 0.12;
    _motion
      // The droplet already leans towards the body under the finger.
      ..to(_merge, 0.16, Springs.calm)
      ..kick(_swell, 7);
  }

  void _lift() {
    if (!_merged) _motion.to(_merge, 0, Springs.part);
  }

  /// How far the body is drawn, and the droplet: the one that is held leads, the
  /// other one hangs on it, and merged they go as one.
  (Offset, Offset) get _pulls {
    final body = _byDrop ? _touch.trail : _touch.pull;
    final drop = _byDrop ? _touch.pull : _touch.trail;
    return (body, Offset.lerp(drop, body, _merge.value.clamp(0.0, 1.0))!);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MeltTheme.brightnessOf(context);
    final base =
        widget.material ??
        (widget.color == null
            ? MeltMaterial.clear(brightness)
            : MeltMaterial.tinted(widget.color!));
    final done = widget.successColor == null ? base : MeltMaterial.tinted(widget.successColor!);
    final ink = widget.foreground ?? readableOn(widget.color ?? base.solid);
    // The own colour was chosen for the button as it waits, not for another glass.
    final inkDone = widget.successColor == null ? ink : readableOn(widget.successColor!);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final h = widget.size.height;
    // Fades the parts, never an Opacity around the glass: that would hide the
    // backdrop from it.
    final shown = widget.enabled ? 1.0 : 0.45;

    MeltFrame frame(Size size) {
      final g = _ActionGeometry(size, _merge.value, _label.value);
      final swell = _swell.value * h * 0.028;
      final (bodyPull, dropPull) = _pulls;
      Rect flip(Rect r) =>
          rtl ? Rect.fromLTRB(size.width - r.right, r.top, size.width - r.left, r.bottom) : r;
      final body = _touch.shape(
        flip(Rect.fromLTRB(-swell * 1.3, -swell, g.bodyEnd + swell * 1.3, h + swell)),
        by: bodyPull,
      );
      final apart = (1 - g.merge).clamp(0.0, 1.0);
      final drop = _touch.shape(flip(g.drop.inflate(swell * apart)), by: dropPull);
      return MeltFrame(
        body: body,
        radius: h,
        drops: [if (g.merge < 0.995) MeltDrop(drop.center, drop.size)],
        melt: g.melt,
        opacity: shown,
        material: MeltMaterial.lerp(base, done, _done.value.clamp(0.0, 1.0)),
        press: _touch.light(h, middle: body.center),
      );
    }

    final core = CustomMultiChildLayout(
      delegate: _ActionLayout(
        merge: _merge,
        label: _label,
        pulls: () => _pulls,
        height: h,
        rtl: rtl,
        relayout: _motion,
      ),
      children: [
        LayoutId(
          id: _Slot.glass,
          child: MeltSurface(frame: frame, repaint: _motion),
        ),
        LayoutId(
          id: _Slot.label,
          child: Opacity(
            opacity: shown,
            child: ControlLabel(
              _text,
              style: _style(_state == MeltActionState.success ? inkDone : ink),
            ),
          ),
        ),
        LayoutId(
          id: _Slot.mark,
          child: Opacity(
            opacity: shown,
            child: _Mark(
              motion: _motion,
              turn: _turn,
              mirrored: rtl,
              icon: widget.icon,
              color: ink,
              read: () => Glyph(
                color: Color.lerp(ink, inkDone, _done.value.clamp(0.0, 1.0))!,
                arrow: 1 - math.max(_spin.value, math.max(_done.value, _check.value)) * 1.6,
                spinner: _spin.value,
                check: _check.value,
              ),
            ),
          ),
        ),
      ],
    );

    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled && !_merged,
      label: widget.label,
      value: _text == widget.label ? null : _text,
      onTap: widget.enabled && !_merged ? _start : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: widget.enabled && !_merged
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              unawaited(_start());
              return null;
            },
          ),
        },
        child: MeltTouchArea(
          touch: _touch,
          enabled: widget.enabled && !_merged,
          onDown: _down,
          onTap: () => unawaited(_start()),
          onCancel: _lift,
          child: FocusRing(
            visible: _focused,
            radius: h / 2,
            child: RepaintBoundary(child: core),
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(EnumProperty('state', _state));
  }
}

/// The arrow, the spinner and the check, or the caller's own icon.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.motion,
    required this.turn,
    required this.mirrored,
    required this.icon,
    required this.color,
    required this.read,
  });

  final MeltMotion motion;
  final Animation<double> turn;
  final bool mirrored;
  final Widget? icon;
  final Color color;
  final Glyph Function() read;

  @override
  Widget build(BuildContext context) {
    final own = icon;
    return CustomPaint(
      painter: GlyphPainter(
        read: () {
          final g = read();
          return own == null ? g : Glyph(color: g.color, spinner: g.spinner, check: g.check);
        },
        turn: turn,
        mirrored: mirrored,
        repaint: Listenable.merge([motion, turn]),
      ),
      child: own == null
          ? null
          : ListenableBuilder(
              listenable: motion,
              builder: (context, child) {
                final shown = read().arrow.clamp(0.0, 1.0);
                return Opacity(
                  opacity: shown,
                  child: Transform.scale(scale: 0.5 + 0.5 * shown, child: child),
                );
              },
              child: IconTheme.merge(
                data: IconThemeData(color: color),
                child: FittedBox(child: own),
              ),
            ),
    );
  }
}

/// Where everything is for one value of the merge, left to right.
class _ActionGeometry {
  _ActionGeometry(this.size, this.merge, double label) : h = size.height {
    final m = merge;
    final apart = h * 1.1 + label;
    final gap = h * 0.17;
    final wholeEnd = size.width;
    // Merging, the body reaches out for the droplet sooner than the droplet
    // comes in, so that they meet halfway.
    final reach = smooth(0, 0.72, m);
    bodyEnd = mix(math.min(apart, size.width - h - gap), wholeEnd, reach);
    final side = mix(h, h * 0.86, smooth(0.2, 1, m));
    final x = mix(size.width - h / 2, size.width - h * 0.5 - h * 0.04, m);
    // Pulled, the droplet stretches towards the body.
    final pull = math.sin(m.clamp(0.0, 1.0) * math.pi) * h * 0.12;
    drop = Rect.fromCenter(
      center: Offset(x - pull * 0.9, h / 2),
      width: side + pull,
      height: side - pull * 0.5,
    );
    mark = Offset(x - pull * 0.6, h / 2);
    // The bridge is softest while the two only touch. Once the droplet is inside,
    // a soft union would swell the body instead of joining it.
    final inside = bodyEnd - drop.left;
    melt = h * 0.72 * smooth(0.02, 0.3, m) * (1 - 0.8 * smooth(0, h * 0.5, inside));
  }

  static double widthFor(double h, double merge, double label) {
    final apart = h * 1.1 + label + h * 0.17 + h;
    final merged = h * 0.5 + label + h * 0.96;
    return mix(apart, merged, merge);
  }

  final Size size;
  final double h;
  final double merge;
  late final double bodyEnd;
  late final Rect drop;
  late final Offset mark;
  late final double melt;
}

enum _Slot { glass, label, mark }

class _ActionLayout extends MultiChildLayoutDelegate {
  _ActionLayout({
    required this.merge,
    required this.label,
    required this.pulls,
    required this.height,
    required this.rtl,
    required super.relayout,
  });

  final MeltSpring merge;
  final MeltSpring label;
  final (Offset, Offset) Function() pulls;
  final double height;
  final bool rtl;

  @override
  Size getSize(BoxConstraints constraints) => constraints.constrain(
    Size(_ActionGeometry.widthFor(height, merge.value, label.value), height),
  );

  @override
  void performLayout(Size size) {
    layoutChild(_Slot.glass, BoxConstraints.tight(size));
    positionChild(_Slot.glass, Offset.zero);

    // What lies on the glass goes where the glass goes.
    final (body, drop) = pulls();
    final g = _ActionGeometry(size, merge.value, label.value);
    final start = mix(height * 0.55, height * 0.5, merge.value);
    final room = math.max(
      0.0,
      mix(g.bodyEnd - height * 0.55, size.width - height * 0.9, merge.value) - start,
    );
    // Only a button that was given too little room cuts its label. Swinging past
    // its place, the droplet may come closer than that for a moment.
    final natural = _ActionGeometry.widthFor(height, merge.value, label.value);
    final text = layoutChild(
      _Slot.label,
      BoxConstraints(maxWidth: size.width < natural - 0.5 ? room : double.infinity),
    );
    positionChild(
      _Slot.label,
      Offset(rtl ? size.width - start - text.width : start, (size.height - text.height) / 2) + body,
    );

    final side = height * 0.4;
    layoutChild(_Slot.mark, BoxConstraints.tight(Size.square(side)));
    final x = rtl ? size.width - g.mark.dx : g.mark.dx;
    positionChild(_Slot.mark, Offset(x - side / 2, g.mark.dy - side / 2) + drop);
  }

  @override
  bool shouldRelayout(_ActionLayout old) =>
      height != old.height || rtl != old.rtl || merge != old.merge || label != old.label;
}
