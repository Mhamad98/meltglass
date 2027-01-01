import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Five colours melted together, and the two dark and light tones of the sheets
/// that are laid over them for words to lie on.
class Batch {
  const Batch(this.colors, {required this.deep, required this.pale});

  final List<Color> colors;
  final Color deep;
  final Color pale;

  static const furnace = Batch(
    [Color(0xFFFF3D1F), Color(0xFFFF5FA2), Color(0xFFFFB300), Color(0xFFFFF6EA), Color(0xFF5A0F1E)],
    deep: Color(0xFF5A0F1E),
    pale: Color(0xFFFFF6EA),
  );

  static const lagoon = Batch(
    [Color(0xFF1238E6), Color(0xFF19D3C5), Color(0xFFDFF6FF), Color(0xFF07123D), Color(0xFFC9F23B)],
    deep: Color(0xFF07123D),
    pale: Color(0xFFDFF6FF),
  );

  static const sea = Batch(
    [Color(0xFF0B6B4F), Color(0xFFA6F0CF), Color(0xFFFFE9C7), Color(0xFFFF6B57), Color(0xFF04352B)],
    deep: Color(0xFF04352B),
    pale: Color(0xFFD9FBEA),
  );

  static const dusk = Batch(
    [Color(0xFF6A2BE8), Color(0xFFFF7A3D), Color(0xFFFFD166), Color(0xFFFFE9F3), Color(0xFF1E0C3F)],
    deep: Color(0xFF1E0C3F),
    pale: Color(0xFFF1E8FF),
  );
}

/// A calm sheet of one colour over the canes: a place for words.
class Sheet {
  /// Covers everything beyond [start] (-0.5 to 0.5 across the picture) in the
  /// direction of [angle], in turns: 0 is right, 0.25 down, 0.5 left, 0.75 up.
  const Sheet(this.angle, this.start, this.color);

  final double angle;
  final double start;
  final Color color;
}

/// One pour of glass. The same numbers always give the same piece.
@immutable
class Pour {
  const Pour(
    this.batch, {
    required this.seed,
    required this.canes,
    required this.twist,
    required this.angle,
    this.sheets = const [],
  });

  final Batch batch;
  final double seed;
  final double canes;
  final double twist;
  final double angle;

  /// At most two.
  final List<Sheet> sheets;

  /// The same glass with other sheets over it.
  Pour under(List<Sheet> sheets) =>
      Pour(batch, seed: seed, canes: canes, twist: twist, angle: angle, sheets: sheets);

  static ui.FragmentProgram? _program;

  /// Loads the shader. Until then a pour is a plain gradient.
  static Future<void> precache() async =>
      _program ??= await ui.FragmentProgram.fromAsset('shaders/art.frag');

  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final program = _program;
    if (program == null) {
      canvas.drawRect(
        rect,
        Paint()..shader = LinearGradient(colors: batch.colors.take(3).toList()).createShader(rect),
      );
      return;
    }
    final shader = program.fragmentShader();
    var i = 0;
    void put(List<double> values) {
      for (final v in values) {
        shader.setFloat(i++, v);
      }
    }

    Sheet at(int k) => k < sheets.length ? sheets[k] : Sheet(0, 1, batch.deep);
    put([size.width, size.height]);
    put([seed, canes, twist, angle]);
    for (var k = 0; k < 2; k++) {
      put([at(k).angle * 2 * math.pi, at(k).start]);
    }
    for (final c in [...batch.colors, at(0).color, at(1).color]) {
      put([c.r, c.g, c.b, 1]);
    }
    // Not disposed here: on the web the recorded picture still reads from it.
    canvas.drawRect(rect, Paint()..shader = shader);
  }
}

/// A picture that is painted once, kept as an image, and only moved after that.
///
/// The art costs real work to draw. Nothing on these pages draws it twice.
class Baked extends StatefulWidget {
  const Baked({
    super.key,
    required this.id,
    required this.paint,
    this.mirrored = false,
    this.moves,
    this.shift,
    this.bleed = 0,
    this.picture,
  });

  /// Names the picture. A new name paints a new one.
  final Object id;

  final void Function(Canvas canvas, Size size) paint;

  /// Flips it, for pages that read from right to left.
  final bool mirrored;

  /// Slides the picture up and down inside its frame, from -1 to 1, whenever
  /// [moves] notifies.
  final double Function()? shift;
  final Listenable? moves;

  /// Is given the finished picture, for glass that has to be told what it lies on.
  final ValueNotifier<ui.Image?>? picture;

  /// How much taller the picture is than its frame, on either side.
  final double bleed;

  @override
  State<Baked> createState() => _BakedState();
}

class _BakedState extends State<Baked> {
  static final _shelf = <(Object, Size), ui.Image>{};
  static const _room = 8;

  (Object, Size)? _key;
  ui.Image? _image;
  Timer? _settle;

  void _bake(Size size, double ratio) {
    final key = (widget.id, size);
    final kept = _shelf.remove(key);
    final image = kept ?? _draw(size, ratio);
    _shelf[key] = image;
    if (_shelf.length > _room) _shelf.remove(_shelf.keys.first)!.dispose();
    _image?.dispose();
    _image = image.clone();
    widget.picture?.value = _image;
    _key = key;
  }

  ui.Image _draw(Size size, double ratio) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    widget.paint(canvas, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((size.width * ratio).ceil(), (size.height * ratio).ceil());
    picture.dispose();
    return image;
  }

  @override
  void dispose() {
    _settle?.cancel();
    widget.picture?.value = null;
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.biggest.isEmpty) return const SizedBox.expand();
      final size = Size(box.maxWidth, box.maxHeight * (1 + widget.bleed * 2));
      final ratio = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
      if (_key != (widget.id, size)) {
        // While a window is being dragged the old picture is stretched, and the
        // new one is poured when the hand lets go.
        if (_image == null || _key!.$1 != widget.id) {
          _bake(size, ratio);
        } else {
          _settle?.cancel();
          _settle = Timer(const Duration(milliseconds: 160), () {
            if (mounted) setState(() => _bake(size, ratio));
          });
        }
      }
      return CustomPaint(
        size: Size.infinite,
        painter: _BakedPainter(_image!, widget.mirrored, widget.bleed, widget.moves, widget.shift),
      );
    },
  );
}

class _BakedPainter extends CustomPainter {
  _BakedPainter(this.image, this.mirrored, this.bleed, Listenable? moves, this.shift)
    : super(repaint: moves);

  final ui.Image image;
  final bool mirrored;
  final double bleed;
  final double Function()? shift;

  @override
  void paint(Canvas canvas, Size size) {
    final extra = size.height * bleed;
    final by = (shift?.call() ?? 0).clamp(-1.0, 1.0) * extra;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (mirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    paintImage(
      canvas: canvas,
      rect: Rect.fromLTWH(0, by - extra, size.width, size.height + extra * 2),
      image: image,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BakedPainter old) => old.image != image || old.mirrored != mirrored;
}
