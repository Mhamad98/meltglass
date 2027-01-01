import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'capture.dart';
import 'motion.dart';
import 'programs.dart';

/// Where the wave of a [MeltSweep] comes from.
enum MeltSweepFrom {
  /// A ring that opens from the control, or from the point that was given.
  control,

  /// The top edge of the stage.
  top,

  /// The bottom edge of the stage.
  bottom,

  /// The left edge of the stage.
  left,

  /// The right edge of the stage.
  right,
}

/// One turn of a page: the old page is struck in towards a point, and a wave of
/// light crosses the screen with the new page behind it.
///
/// It is meant for the one moment that turns a screen into another: paid,
/// signed in, published, dark to light. Not for every link.
///
/// ```dart
/// MeltSlideToConfirm(
///   label: 'Slide to pay',
///   onConfirm: () => bank.pay(),
///   sweep: MeltSweep(
///     change: () => Navigator.of(context).pushReplacement(
///       MeltSweep.route((context) => const PaidPage()),
///     ),
///   ),
/// )
/// ```
///
/// It needs a [MeltStage] above the page.
@immutable
class MeltSweep {
  /// Creates a turn.
  const MeltSweep({
    required this.change,
    this.from = MeltSweepFrom.control,
    this.colors = defaultColors,
    this.haptics = true,
  }) : assert(colors.length == 4, 'A wave has four colours');

  /// Cyan, blue, violet and rose.
  static const List<Color> defaultColors = [
    Color(0xFF1CC8FF),
    Color(0xFF2F6BFF),
    Color(0xFF8B45FF),
    Color(0xFFFF5C9E),
  ];

  /// Turns the page: a navigation, or a state update. Called while the old page
  /// still covers the screen. The new page has to be there on the next frame, so
  /// load what it needs before, and navigate with [route].
  final VoidCallback change;

  /// Where the wave comes from.
  final MeltSweepFrom from;

  /// Four colours that run into one another along the wave.
  final List<Color> colors;

  /// Whether the strike is felt as well as seen.
  final bool haptics;

  /// A route that is there at once, as [change] needs it. Going back it fades.
  static PageRoute<T> route<T>(WidgetBuilder builder, {RouteSettings? settings}) =>
      PageRouteBuilder<T>(
        settings: settings,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, _, _) => builder(context),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      );
}

/// The place a [MeltSweep] plays in. Wrap the whole app in one:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) => MeltStage(child: child!),
/// )
/// ```
///
/// While nothing plays, the stage only paints its child.
class MeltStage extends StatefulWidget {
  /// Creates a stage around [child].
  const MeltStage({super.key, required this.child});

  /// The pages.
  final Widget child;

  /// The stage around [context], if there is one.
  static MeltStageState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<MeltStageState>();

  /// The stage around [context].
  static MeltStageState of(BuildContext context) {
    final stage = maybeOf(context);
    if (stage != null) return stage;
    throw FlutterError.fromParts([
      ErrorSummary('No MeltStage found.'),
      ErrorDescription('A MeltSweep plays over the whole page and needs a MeltStage above it.'),
      ErrorHint('Add `builder: (context, child) => MeltStage(child: child!)` to your app.'),
    ]);
  }

  @override
  State<MeltStage> createState() => MeltStageState();
}

enum _Act { rest, lean, strike, wave }

/// The state of a [MeltStage]. Get it with [MeltStage.of].
class MeltStageState extends State<MeltStage> with TickerProviderStateMixin {
  // How far in the page leans: pulled by a slide, held while the work runs, and
  // struck when it is done.
  static const _pulled = 0.45;
  static const _held = 1.25;
  static const _struck = 1.9;
  static const _strikeTime = Duration(milliseconds: 250);

  static const _pullSpring = MeltSpringSpec(34);
  static const _holdSpring = MeltSpringSpec(3.4);
  static const _strikeSpring = MeltSpringSpec(15, 0.9);
  static const _leaveSpring = MeltSpringSpec(13);
  static const _releaseSpring = MeltSpringSpec(15, 0.5);

  late final MeltMotion _motion = MeltMotion(vsync: this)..addListener(_settled);
  late final MeltSpring _lean = _motion.spring(0, _pullSpring);
  late final AnimationController _wave = AnimationController(vsync: this, duration: _Wave.length);
  late final Listenable _repaint = Listenable.merge([_motion, _wave]);

  final GlobalKey _view = GlobalKey();
  _Act _act = _Act.rest;
  Object? _owner;
  Offset _point = Offset.zero;
  MeltSweep? _sweep;
  Rect _source = Rect.zero;
  ui.Image? _old;
  ui.Image? _oldSoft;
  ui.Image? _oldTone;
  List<_Spark> _sparks = const [];
  Timer? _timer;
  Completer<void>? _turned;

  _RenderStage? get _render => _view.currentContext?.findRenderObject() as _RenderStage?;

  /// Whether a page is being turned.
  bool get isSweeping => _act == _Act.strike || _act == _Act.wave;

  bool get _plays =>
      mounted &&
      MeltPrograms.stage != null &&
      !_motion.reduced &&
      TickerMode.valuesOf(context).enabled &&
      (_render?.hasSize ?? false) &&
      !_render!.size.isEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(Meltglass.precache());
    _wave.addStatusListener((status) {
      if (status == AnimationStatus.completed) _rest();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _wave.dispose();
    _motion.dispose();
    _forget();
    if (!(_turned?.isCompleted ?? true)) _turned!.complete();
    super.dispose();
  }

  void _forget() {
    _old?.dispose();
    _oldSoft?.dispose();
    _oldTone?.dispose();
    _old = _oldSoft = _oldTone = null;
  }

  /// Turns the page.
  ///
  /// With [work] the page leans in towards [at] while it runs, and is let go
  /// again if it throws (the error is passed on). [at] is a point of the screen,
  /// the middle of the stage by default.
  ///
  /// Completes once the new page is there, while the wave still plays. Without
  /// animations [MeltSweep.change] is simply called.
  Future<void> sweep(MeltSweep sweep, {Offset? at, FutureOr<void> Function()? work}) async {
    final owner = Object();
    final box = _render;
    final point =
        at ??
        (box != null && box.hasSize
            ? box.localToGlobal(box.size.center(Offset.zero))
            : Offset.zero);
    if (work != null) {
      hold(owner, point);
      try {
        await work();
      } catch (_) {
        letGo(owner);
        rethrow;
      }
    }
    await turn(owner, sweep, Rect.fromCenter(center: point, width: 24, height: 24));
  }

  bool _mayLean(Object owner) =>
      _plays && (_act == _Act.rest || (_act == _Act.lean && identical(_owner, owner)));

  void _leanTo(Object owner, Offset point, double lean, MeltSpringSpec spring) {
    _owner = owner;
    _act = _Act.lean;
    _point = _render!.globalToLocal(point);
    _motion.to(_lean, lean, spring);
  }

  /// For controls: leans the page in by [amount], 0 to 1, as a finger pulls.
  void pull(Object owner, Offset point, double amount) {
    if (!_mayLean(owner)) return;
    final lean = _pulled * math.pow(amount.clamp(0.0, 1.0), 2.2);
    if (_act == _Act.rest && lean < 0.002) return;
    _leanTo(owner, point, lean, _pullSpring);
  }

  /// For controls: holds the page in while work runs.
  void hold(Object owner, Offset point) {
    if (_mayLean(owner)) _leanTo(owner, point, _held, _holdSpring);
  }

  /// For controls: lets a page go that [owner] has pulled or held.
  void letGo(Object owner) {
    if (_act != _Act.lean || !identical(_owner, owner)) return;
    _motion.to(_lean, 0, _releaseSpring);
  }

  /// For controls: strikes the page and turns it behind the wave, [beat] after
  /// the work is done. [source] is the control's place on the screen.
  Future<void> turn(Object owner, MeltSweep sweep, Rect source, {Duration beat = Duration.zero}) {
    if (!_mayLean(owner)) {
      // Nothing can play, or another page is being turned: only turn it.
      sweep.change();
      return Future.value();
    }
    final box = _render!;
    _sweep = sweep;
    _source = box.globalToLocal(source.topLeft) & source.size;
    _point = _source.center;
    _owner = owner;
    _act = _Act.strike;
    final done = _turned = Completer<void>();
    _timer?.cancel();
    if (beat == Duration.zero) {
      _strike();
    } else {
      _motion.to(_lean, _held, _holdSpring);
      _timer = Timer(beat, _strike);
    }
    return done.future;
  }

  void _strike() {
    if (_sweep!.haptics) unawaited(HapticFeedback.heavyImpact());
    _motion.to(_lean, _struck, _strikeSpring);
    _timer = Timer(_strikeTime, _launch);
  }

  void _launch() {
    final sweep = _sweep!;
    final render = _render;
    final old = render?.capture();
    if (old == null) {
      _rest();
      sweep.change();
      return;
    }
    _old = old;
    _oldSoft = _StageLayer.soften(old, 2 * render!.pixelRatio, 1.6);
    _oldTone = _StageLayer.soften(_oldSoft!, 8, 3);
    _sparks = _Spark.scatter(sweep.colors);
    _act = _Act.wave;
    _wave.value = 0;
    render.markNeedsPaint();
    try {
      sweep.change();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'meltglass',
          context: ErrorDescription('while turning a page in MeltSweep.change'),
        ),
      );
    }
    // The old page stays in front until the new one has been built and painted.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || _act != _Act.wave) return;
        unawaited(_wave.forward(from: 0).orCancel.catchError((_) {}));
        _motion.to(_lean, 0, _leaveSpring);
        if (!_turned!.isCompleted) _turned!.complete();
      })
      ..scheduleFrame();
  }

  // Touched, the new page is wanted: the wave hurries out of the way.
  void _hurry(PointerDownEvent _) {
    if (_act == _Act.wave && _wave.isAnimating) {
      unawaited(
        _wave
            .animateTo(1, duration: const Duration(milliseconds: 260), curve: Curves.easeOut)
            .orCancel
            .catchError((_) {}),
      );
    }
  }

  void _settled() {
    if (_act == _Act.lean && _lean.atRest && _lean.value == 0) _rest();
  }

  void _rest() {
    _act = _Act.rest;
    _owner = null;
    _sweep = null;
    _timer?.cancel();
    _forget();
    _lean
      ..value = 0
      ..target = 0
      ..velocity = 0;
    if (!(_turned?.isCompleted ?? true)) _turned!.complete();
    _render?.markNeedsPaint();
  }

  _StageFrame? _frame(Size size) {
    if (_act == _Act.rest || MeltPrograms.stage == null) return null;
    return _StageFrame(
      point: _point,
      lean: _lean.value,
      old: _old,
      oldSoft: _oldSoft,
      oldTone: _oldTone,
      wave: _act == _Act.wave
          ? _Wave(size, _sweep!, _source, _wave.value * _Wave.length.inMicroseconds / 1e6)
          : null,
      sparks: _sparks,
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _hurry,
    child: _StageView(
      key: _view,
      read: _frame,
      repaint: _repaint,
      pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? View.of(context).devicePixelRatio,
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

/// Where the wave is at one moment.
class _Wave {
  _Wave(this.size, MeltSweep sweep, Rect source, this.t) : colors = sweep.colors {
    // Lengths grow a little with the screen: the wave was drawn on a phone.
    unit = math.sqrt(size.width * size.height / (393 * 852)).clamp(0.85, 1.9);
    final w = size.width;
    final h = size.height;
    // From an edge the front is a piece of a large ring that starts outside.
    final bow = math.max(w, h) * 1.1;
    final (o, r, n) = switch (sweep.from) {
      MeltSweepFrom.control => (source.center, source.shortestSide / 2, 1.0),
      MeltSweepFrom.top => (Offset(source.center.dx, -bow), bow - 70, 5.0),
      MeltSweepFrom.bottom => (Offset(source.center.dx, h + bow), bow - 70, 5.0),
      MeltSweepFrom.left => (Offset(-bow, source.center.dy), bow - 70, 5.0),
      MeltSweepFrom.right => (Offset(w + bow, source.center.dy), bow - 70, 5.0),
    };
    origin = o;
    start = r;
    lobes = n;
    reach = [
      Offset.zero,
      Offset(w, 0),
      Offset(0, h),
      Offset(w, h),
    ].map((c) => (c - origin).distance).reduce(math.max);
  }

  static const length = Duration(milliseconds: 2800);
  static const _travel = 2.1;
  static const _way = Cubic(0.24, 0.5, 0.36, 1);

  final Size size;
  final List<Color> colors;
  final double t;
  late final double unit;
  late final Offset origin;
  late final double start;
  late final double lobes;
  late final double reach;

  double get _x => (t / _travel).clamp(0.0, 1.0);
  double get moved => _way.transform(_x);
  double get radius => mix(start - 8, reach + 190 * unit, moved);
  double get strength => smooth(0, 0.018, _x) * (1 - smooth(0.72, 1, _x));
  double get rim => smooth(0.05, 0.3, t) * (1 - smooth(2.4, 2.8, t));

  /// The colour on the edges goes the way it came, a moment later.
  double get cleared => mix(start - 240, reach + 130, smooth(0.6, 2.7, t));
}

/// A speck of light that the wave throws off.
class _Spark {
  _Spark(this.heading, this.pace, this.drift, this.life, this.size, this.phase, this.color);

  static List<_Spark> scatter(List<Color> colors) {
    final random = math.Random(7);
    return List.generate(60, (i) {
      final small = random.nextDouble();
      return _Spark(
        (i + random.nextDouble()) / 60 * 2 * math.pi,
        0.3 + 0.66 * math.sqrt(random.nextDouble()),
        14 + 40 * random.nextDouble(),
        0.9 + 1.5 * random.nextDouble(),
        0.9 + 1.7 * small * small,
        random.nextDouble() * 2 * math.pi,
        colors[i % 4],
      );
    });
  }

  final double heading;
  final double pace;
  final double drift;
  final double life;
  final double size;
  final double phase;
  final Color color;

  void paint(Canvas canvas, _Wave w, Paint paint) {
    final a =
        (1 - smooth(life * 0.5, life, w.t)) *
        smooth(0, 0.12, w.t) *
        (0.55 + 0.45 * math.sin(w.t * (9 + pace * 8) + phase));
    if (a <= 0.01) return;
    var angle = heading;
    if (w.lobes > 1) {
      // Only the piece of the large ring that is on the screen has sparks.
      final to = w.size.center(Offset.zero) - w.origin;
      angle = to.direction + (heading / math.pi - 1) * 0.62;
    }
    final out = w.start + (w.radius - w.start) * pace + drift * w.t;
    final sway = 6 * math.sin(3 * w.t + phase);
    final dir = Offset(math.cos(angle), math.sin(angle));
    final at = w.origin + dir * out + Offset(-dir.dy, dir.dx) * sway;
    if (!(Offset.zero & w.size).contains(at)) return;
    canvas.drawCircle(at, size * w.unit, paint..color = color.withValues(alpha: a * 0.9));
  }
}

class _StageFrame {
  const _StageFrame({
    required this.point,
    required this.lean,
    required this.old,
    required this.oldSoft,
    required this.oldTone,
    required this.wave,
    required this.sparks,
  });

  final Offset point;
  final double lean;
  final ui.Image? old;
  final ui.Image? oldSoft;
  final ui.Image? oldTone;
  final _Wave? wave;
  final List<_Spark> sparks;
}

class _StageView extends SingleChildRenderObjectWidget {
  const _StageView({
    super.key,
    required this.read,
    required this.repaint,
    required this.pixelRatio,
    required super.child,
  });

  final _StageFrame? Function(Size size) read;
  final Listenable repaint;
  final double pixelRatio;

  @override
  _RenderStage createRenderObject(BuildContext context) => _RenderStage(read, repaint, pixelRatio);

  @override
  void updateRenderObject(BuildContext context, _RenderStage renderObject) =>
      renderObject.pixelRatio = pixelRatio;
}

class _RenderStage extends RenderProxyBox {
  _RenderStage(this._read, this._repaint, this._pixelRatio);

  final _StageFrame? Function(Size size) _read;
  final Listenable _repaint;
  final LayerHandle<_StageLayer> _handle = LayerHandle();

  double get pixelRatio => _pixelRatio;
  double _pixelRatio;
  set pixelRatio(double value) {
    if (value == _pixelRatio) return;
    _pixelRatio = value;
    markNeedsPaint();
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  /// A picture of the page as it is, without the lean.
  ui.Image? capture() => _handle.layer?.capture();

  @override
  void paint(PaintingContext context, Offset offset) {
    final frame = size.isEmpty ? null : _read(size);
    if (frame == null) {
      _handle.layer = null;
      super.paint(context, offset);
      return;
    }
    final layer = _handle.layer ??= _StageLayer(MeltPrograms.stage!.fragmentShader());
    layer
      ..offset = offset
      ..size = size
      ..pixelRatio = pixelRatio
      ..frame = frame;
    context.pushLayer(layer, super.paint, Offset.zero);
  }

  @override
  void dispose() {
    _handle.layer = null;
    super.dispose();
  }
}

/// Draws the live page into a picture on every frame and the stage from it.
class _StageLayer extends CaptureLayer {
  _StageLayer(this._shader);

  final ui.FragmentShader _shader;
  late Size size;
  late double pixelRatio;
  late _StageFrame frame;
  ui.Picture? _picture;
  bool _capturing = false;

  @override
  double? get captureRatio => _capturing ? pixelRatio : null;

  // The page under the stage may change by itself (a spinner) while the lean
  // rests.
  @override
  bool get alwaysNeedsAddToScene => true;

  ui.Image capture() {
    final builder = ui.SceneBuilder()
      ..pushTransform(Matrix4.diagonal3Values(pixelRatio, pixelRatio, 1).storage);
    _capturing = true;
    try {
      addChildrenToScene(builder);
    } finally {
      _capturing = false;
    }
    builder.pop();
    final scene = builder.build();
    try {
      return scene.toImageSync((size.width * pixelRatio).ceil(), (size.height * pixelRatio).ceil());
    } finally {
      scene.dispose();
    }
  }

  /// A blurred copy, [by] times smaller. Large blurs read this one, so that a few readings
  /// are enough for a smooth result.
  static ui.Image soften(ui.Image image, double by, double sigma) {
    final scale = 1 / by;
    final w = math.max((image.width * scale).round(), 1);
    final h = math.max((image.height * scale).round(), 1);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
    );
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(w, h);
    } finally {
      picture.dispose();
    }
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    final live = capture();
    final soft = soften(live, 2 * pixelRatio, 1.6);
    final tone = frame.wave == null ? null : soften(soft, 8, 3);
    final recorder = ui.PictureRecorder();
    _paint(Canvas(recorder), live, soft, tone ?? soft);
    live.dispose();
    soft.dispose();
    tone?.dispose();
    _picture?.dispose();
    _picture = recorder.endRecording();
    builder.addPicture(offset, _picture!);
  }

  void _paint(Canvas canvas, ui.Image live, ui.Image soft, ui.Image tone) {
    final wave = frame.wave;
    final unit = wave?.unit ?? 1.0;
    final span = size.shortestSide.clamp(280.0, 720.0);
    final strength = wave?.strength ?? 0;
    final colors = wave?.colors ?? MeltSweep.defaultColors;
    var i = 0;
    void put(double a, [double? b, double? c, double? d]) {
      _shader.setFloat(i++, a);
      if (b != null) _shader.setFloat(i++, b);
      if (c != null) _shader.setFloat(i++, c);
      if (d != null) _shader.setFloat(i++, d);
    }

    put(size.width, size.height);
    put(frame.point.dx, frame.point.dy, frame.lean * 0.19, 0.55 * span);
    put(15 * frame.lean.clamp(0.0, 2.0), 10 * unit, wave?.t ?? 0, wave?.lobes ?? 1);
    // Without a wave the front has not left: all of the page is ahead of it.
    put(
      wave?.origin.dx ?? 0,
      wave?.origin.dy ?? 0,
      wave == null || wave.t == 0 ? -1e5 : wave.radius,
      strength,
    );
    put(62 * unit, 20 * unit, 3.2 * unit, 9 * unit * smooth(0, 0.5, wave?.t ?? 0));
    put(80 * unit, 230 * unit, 0.9, 1 / pixelRatio);
    put(0.8 * (wave?.rim ?? 0), wave?.cleared ?? 0, 15 * unit, 46);
    for (final c in colors) {
      put(c.r, c.g, c.b, 1);
    }
    _shader
      ..setImageSampler(0, frame.old ?? live, filterQuality: FilterQuality.low)
      ..setImageSampler(1, frame.oldSoft ?? soft, filterQuality: FilterQuality.low)
      ..setImageSampler(2, live, filterQuality: FilterQuality.low)
      ..setImageSampler(3, soft, filterQuality: FilterQuality.low)
      ..setImageSampler(4, frame.oldTone ?? tone, filterQuality: FilterQuality.low)
      ..setImageSampler(5, tone, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = _shader);
    if (wave != null && wave.t > 0) {
      final paint = Paint();
      for (final spark in frame.sparks) {
        spark.paint(canvas, wave, paint);
      }
    }
  }

  @override
  void dispose() {
    _picture?.dispose();
    _shader.dispose();
    super.dispose();
  }
}
