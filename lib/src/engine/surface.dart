import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'capture.dart';
import 'material.dart';
import 'programs.dart';

/// A round blob of glass that melts into the body when it comes near.
@immutable
class MeltDrop {
  /// Creates a droplet [size] large around [center].
  const MeltDrop(this.center, this.size, {this.tint});

  /// Its middle, from the surface's top-left corner.
  final Offset center;

  /// Its size. Unequal sides make a stretched droplet.
  final Size size;

  /// Its own colour, in place of the material's tint. Where two colours have
  /// flowed together they run into each other.
  final Color? tint;

  /// The box around it.
  Rect get rect => Rect.fromCenter(center: center, width: size.width, height: size.height);
}

/// Light let into the glass by a touch.
@immutable
class MeltPress {
  /// Creates a light at [center].
  const MeltPress(this.center, this.radius, this.amount);

  /// Where the touch landed.
  final Offset center;

  /// How far the light reaches.
  final double radius;

  /// How bright it is, from 0 to 1.
  final double amount;
}

/// The glass on one frame: a body and the droplets around it.
@immutable
class MeltFrame {
  /// Creates a frame.
  const MeltFrame({
    required this.body,
    required this.radius,
    required this.material,
    this.drops = const [],
    this.dropRadius = double.infinity,
    this.melt = 0,
    this.press,
    this.opacity = 1,
    this.backdrop,
  }) : assert(drops.length <= maxDrops);

  /// The most droplets one surface can hold.
  static const int maxDrops = 7;

  /// The main shape.
  final Rect body;

  /// Corner radius of [body]. Larger than half its height makes a pill.
  final double radius;

  /// Droplets, at most [maxDrops].
  final List<MeltDrop> drops;

  /// The largest corner radius of a droplet. By default they are fully round.
  final double dropRadius;

  /// How close shapes must be, in logical pixels, before they flow together.
  final double melt;

  /// What the glass is made of.
  final MeltMaterial material;

  /// Light from a touch.
  final MeltPress? press;

  /// Opacity of the whole surface.
  final double opacity;

  /// A picture of what lies behind the surface, covering its whole box.
  ///
  /// Only used where the renderer cannot read the screen, such as on the web:
  /// with it, the glass bends there too. Keep it alive while it is shown.
  final ui.Image? backdrop;

  double get _reach =>
      material.shadow <= 0 ? 2 : material.shadowDrop.abs() + material.shadowSoftness * 1.8 + 2;

  Rect get _paintBounds {
    var r = body;
    for (final d in drops) {
      r = r.expandToInclude(d.rect);
    }
    return r.inflate(_reach);
  }
}

double _same(double alpha) => alpha;

/// Writes the uniforms in the order glass_core.glsl declares them.
void _writeUniforms(
  ui.FragmentShader shader,
  MeltFrame f, {
  required Offset origin,
  required double scale,
  required double pixel,
  required double tintAlpha,
  double Function(double alpha) dropAlpha = _same,
  Size box = const Size(1, 1),
}) {
  final m = f.material;
  final half = math.max(math.min(f.body.width, f.body.height) / 2, 0.0);
  var i = 0;
  void put(double a, double b, double c, double d) {
    shader
      ..setFloat(i++, a)
      ..setFloat(i++, b)
      ..setFloat(i++, c)
      ..setFloat(i++, d);
  }

  // uSize: the engine fills it in for image filters, the lite shader ignores it.
  shader
    ..setFloat(i++, box.width)
    ..setFloat(i++, box.height);
  put(origin.dx, origin.dy, scale, 0);
  put(
    f.body.center.dx,
    f.body.center.dy,
    math.max(f.body.width / 2, 0),
    math.max(f.body.height / 2, 0),
  );
  put(math.min(f.radius, half), f.melt, f.drops.length.toDouble(), pixel);
  for (var k = 0; k < MeltFrame.maxDrops; k++) {
    if (k < f.drops.length) {
      final d = f.drops[k];
      put(d.center.dx, d.center.dy, d.size.width / 2, d.size.height / 2);
    } else {
      put(0, 0, 0, 0);
    }
  }
  put(m.bend, m.bevel * half, m.split, m.zoom);
  put(m.tint.r, m.tint.g, m.tint.b, tintAlpha);
  put(m.rim, m.sheen, m.shade, m.mirror);
  final p = f.press;
  put(p?.center.dx ?? 0, p?.center.dy ?? 0, p?.radius ?? 1, p?.amount ?? 0);
  put(m.shadowDrop, m.shadowSoftness, m.shadow, f.opacity.clamp(0, 1));
  final own = f.drops.any((d) => d.tint != null);
  final thickest = f.drops.fold(half, (a, d) => math.max(a, d.size.shortestSide / 2));
  put(math.min(f.dropRadius, 1e4), own ? 1 : 0, thickest, 0);
  for (var k = 0; k < MeltFrame.maxDrops; k++) {
    final t = own && k < f.drops.length ? f.drops[k].tint : null;
    if (t == null) {
      put(m.tint.r, m.tint.g, m.tint.b, tintAlpha);
    } else {
      put(t.r, t.g, t.b, dropAlpha(t.a));
    }
  }
}

/// Draws glass behind [child].
///
/// This is the layer every control in the package is built on. [frame] is
/// asked for the shape on each paint, and the surface repaints, without
/// rebuilding or laying out, whenever [repaint] notifies.
///
/// The glass may reach past the widget's own box. It does not refract inside an
/// ancestor that paints to its own buffer, such as an [Opacity] between 0 and 1:
/// there it sees only what that buffer holds. Fade a surface with
/// [MeltFrame.opacity] instead.
class MeltSurface extends StatefulWidget {
  /// Creates a surface.
  const MeltSurface({super.key, required this.frame, this.repaint, this.tier, this.child});

  /// Describes the glass for a box of the given size.
  final MeltFrame Function(Size size) frame;

  /// Repaints the surface when it notifies.
  final Listenable? repaint;

  /// Forces a tier. By default the best one the renderer can draw, or
  /// [MeltTier.solid] when the platform asks for high contrast.
  final MeltTier? tier;

  /// Painted on top of the glass.
  final Widget? child;

  @override
  State<MeltSurface> createState() => _MeltSurfaceState();
}

class _MeltSurfaceState extends State<MeltSurface> {
  @override
  void initState() {
    super.initState();
    Meltglass.precache();
  }

  @override
  Widget build(BuildContext context) {
    final tier =
        widget.tier ?? (MediaQuery.highContrastOf(context) ? MeltTier.solid : Meltglass.bestTier);
    return ValueListenableBuilder(
      valueListenable: MeltPrograms.ready,
      builder: (context, ready, child) => _RawSurface(
        frame: widget.frame,
        repaint: widget.repaint,
        tier: tier,
        ready: ready,
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _RawSurface extends SingleChildRenderObjectWidget {
  const _RawSurface({
    required this.frame,
    required this.repaint,
    required this.tier,
    required this.ready,
    required this.pixelRatio,
    super.child,
  });

  final MeltFrame Function(Size size) frame;
  final Listenable? repaint;
  final MeltTier tier;
  final bool ready;
  final double pixelRatio;

  @override
  RenderMeltSurface createRenderObject(BuildContext context) =>
      RenderMeltSurface(frame, repaint, tier, ready, pixelRatio);

  @override
  void updateRenderObject(BuildContext context, RenderMeltSurface renderObject) {
    renderObject
      ..frame = frame
      ..repaint = repaint
      ..configure(tier, ready, pixelRatio);
  }
}

/// Paints a [MeltFrame].
class RenderMeltSurface extends RenderProxyBox {
  /// Creates the render object behind [MeltSurface].
  RenderMeltSurface(this._frame, this._repaint, this._tier, this._ready, this._pixelRatio);

  MeltFrame Function(Size) _frame;
  set frame(MeltFrame Function(Size) value) {
    _frame = value;
    markNeedsPaint();
  }

  Listenable? _repaint;
  set repaint(Listenable? value) {
    if (identical(_repaint, value)) return;
    if (attached) _repaint?.removeListener(markNeedsPaint);
    _repaint = value;
    if (attached) _repaint?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  MeltTier _tier;
  bool _ready;
  double _pixelRatio;

  /// Applies what the widget knows about its surroundings.
  void configure(MeltTier tier, bool ready, double pixelRatio) {
    if (tier == _tier && ready == _ready && pixelRatio == _pixelRatio) return;
    _tier = tier;
    _ready = ready;
    _pixelRatio = pixelRatio;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  bool get _refracts => _tier == MeltTier.full && _ready && MeltPrograms.backdrop != null;

  ui.FragmentShader? _liteShader;
  ui.FragmentShader? _pictureShader;
  final LayerHandle<_BackdropGlassLayer> _handle = LayerHandle();

  @override
  bool get alwaysNeedsCompositing => _refracts;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final f = _frame(size);
    if (f.opacity <= 0) {
      _handle.layer = null;
      super.paint(context, offset);
      return;
    }
    if (_refracts) {
      final layer = _handle.layer ??= _BackdropGlassLayer(MeltPrograms.backdrop!.fragmentShader());
      layer
        ..frame = f
        ..origin = offset;
      context.pushLayer(layer, super.paint, offset);
      return;
    }
    _handle.layer = null;
    _paintFlat(context.canvas, offset, f);
    super.paint(context, offset);
  }

  void _paintFlat(Canvas canvas, Offset offset, MeltFrame f) {
    final m = f.material;
    final program = MeltPrograms.lite;
    // Without a backdrop to bend, the glass covers a little more so that what is
    // written on it stays readable.
    final solid = _tier == MeltTier.solid;
    final tint = solid ? m.solid : m.tint;
    final alpha = solid ? 1.0 : mixAlpha(m.tint.a);
    final picture = solid ? null : f.backdrop;
    if (_ready && picture != null && MeltPrograms.picture != null) {
      final shader = _pictureShader ??= MeltPrograms.picture!.fragmentShader();
      _writeUniforms(
        shader,
        f,
        origin: offset,
        scale: 1,
        pixel: 1 / _pixelRatio,
        tintAlpha: m.tint.a,
        box: size,
      );
      shader.setImageSampler(0, picture, filterQuality: FilterQuality.low);
      canvas.drawRect(f._paintBounds.shift(offset), Paint()..shader = shader);
      return;
    }
    if (_ready && program != null) {
      final shader = _liteShader ??= program.fragmentShader();
      _writeUniforms(
        shader,
        solid ? _with(f, m.copyWith(tint: m.solid)) : f,
        origin: offset,
        scale: 1,
        pixel: 1 / _pixelRatio,
        tintAlpha: alpha,
        dropAlpha: solid ? (_) => 1 : mixAlpha,
      );
      canvas.drawRect(f._paintBounds.shift(offset), Paint()..shader = shader);
      return;
    }
    final paint = Paint()..color = tint.withValues(alpha: alpha * f.opacity);
    final body = RRect.fromRectAndRadius(f.body.shift(offset), Radius.circular(f.radius));
    var path = Path()..addRRect(body);
    for (final d in f.drops) {
      final r = d.rect.shift(offset);
      final drop = Path()
        ..addRRect(
          RRect.fromRectAndRadius(r, Radius.circular(math.min(r.shortestSide / 2, f.dropRadius))),
        );
      if (d.tint case final own?) {
        final cover = (solid ? 1.0 : mixAlpha(own.a)) * f.opacity;
        canvas.drawPath(drop, Paint()..color = own.withValues(alpha: cover));
      } else {
        path = Path.combine(PathOperation.union, path, drop);
      }
    }
    canvas.drawPath(path, paint);
  }

  /// How much a tint of [alpha] covers when there is no refraction under it.
  @visibleForTesting
  static double mixAlpha(double alpha) => alpha + (1 - alpha) * 0.38;

  static MeltFrame _with(MeltFrame f, MeltMaterial material) => MeltFrame(
    body: f.body,
    radius: f.radius,
    drops: f.drops,
    dropRadius: f.dropRadius,
    melt: f.melt,
    press: f.press,
    opacity: f.opacity,
    backdrop: f.backdrop,
    material: material,
  );

  @override
  void dispose() {
    _handle.layer = null;
    _liteShader?.dispose();
    _pictureShader?.dispose();
    super.dispose();
  }
}

/// Filters what has been painted so far through the glass shader.
///
/// The shader works in the coordinates of the screen, so the surface's place is
/// read from the layer tree each time a scene is built. That keeps the glass
/// true while an ancestor scrolls or moves it without repainting it.
class _BackdropGlassLayer extends ContainerLayer {
  _BackdropGlassLayer(this._shader);

  final ui.FragmentShader _shader;
  late MeltFrame frame;
  Offset origin = Offset.zero;

  // Only says "add me again when a frame is made". It never asks for a frame.
  @override
  bool get alwaysNeedsAddToScene => true;

  Matrix4 _toScreen() {
    final chain = <ContainerLayer>[];
    final m = Matrix4.identity();
    for (ContainerLayer? l = this; l != null; l = l.parent) {
      if (l is CaptureLayer && l.captureRatio != null) {
        final ratio = l.captureRatio!;
        m.setEntry(0, 0, ratio);
        m.setEntry(1, 1, ratio);
        break;
      }
      chain.add(l);
    }
    for (var i = chain.length - 1; i > 0; i--) {
      chain[i].applyTransform(chain[i - 1], m);
    }
    return m;
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    final m = _toScreen();
    final scale = m.getMaxScaleOnAxis();
    final bounds = frame._paintBounds.shift(origin);
    if (scale > 0 && !bounds.isEmpty) {
      _writeUniforms(
        _shader,
        frame,
        origin: MatrixUtils.transformPoint(m, origin),
        scale: scale,
        pixel: 1 / scale,
        tintAlpha: frame.material.tint.a,
      );
      ui.ImageFilter filter = ui.ImageFilter.shader(_shader);
      final frost = frame.material.frost;
      if (frost > 0.05) {
        filter = ui.ImageFilter.compose(
          outer: filter,
          inner: ui.ImageFilter.blur(sigmaX: frost, sigmaY: frost, tileMode: TileMode.mirror),
        );
      }
      builder
        ..pushClipRect(bounds)
        ..pushBackdropFilter(filter)
        ..pop()
        ..pop();
    }
    addChildrenToScene(builder);
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}
