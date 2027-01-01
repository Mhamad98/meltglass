import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The word "melt", drawn by hand: thick round strokes whose stems have begun
/// to run.
///
/// There is no font behind it, so it is the same on every platform.
abstract final class Wordmark {
  /// The box the letters are drawn in.
  static const Size box = Size(400, 264);

  /// Width over height.
  static double get aspect => box.width / box.height;

  static const _pen = 39.0;

  static final Path _strokes = Path()
    // m: its stems are runs.
    ..moveTo(20, 122)
    ..cubicTo(20, 64, 77, 64, 77, 122)
    ..moveTo(77, 122)
    ..cubicTo(77, 64, 134, 64, 134, 122)
    // e
    ..moveTo(261, 148)
    ..cubicTo(244, 172, 173, 174, 173, 121)
    ..cubicTo(173, 62, 264, 62, 264, 119);

  static final Path _bars = Path()
    ..moveTo(178, 122)
    ..lineTo(262, 122)
    ..moveTo(339, 88)
    ..lineTo(387, 88);

  // The stems: x, top, where the glass gathers.
  static const _stems = [
    (20.0, 120.0, 150.0),
    (77.0, 118.0, 208.0),
    (134.0, 118.0, 168.0),
    (307.0, 20.0, 194.0),
    (361.0, 44.0, 160.0),
  ];

  static final Path _runs = () {
    final path = Path();
    for (final (x, top, end) in _stems) {
      const half = _pen / 2;
      const neck = half * 0.8;
      final y = end - 34;
      path
        ..moveTo(x - half, top)
        ..arcToPoint(Offset(x + half, top), radius: const Radius.circular(half))
        ..lineTo(x + half, math.max(y - 40, top))
        ..cubicTo(x + half, y - 14, x + neck, y - 16, x + neck, y)
        ..cubicTo(x + neck, y + 14, x + half, y + 16, x + half, end)
        ..arcToPoint(Offset(x - half, end), radius: const Radius.circular(half))
        ..cubicTo(x - half, y + 16, x - neck, y + 14, x - neck, y)
        ..cubicTo(x - neck, y - 16, x - half, y - 14, x - half, math.max(y - 40, top))
        ..close();
    }
    // The drop that has just let go.
    return path
      ..moveTo(307, 223)
      ..cubicTo(310, 233, 319.5, 239, 319.5, 250)
      ..arcToPoint(const Offset(294.5, 250), radius: const Radius.circular(12.5))
      ..cubicTo(294.5, 239, 304, 233, 307, 223)
      ..close();
  }();

  static void _letters(Canvas canvas, Paint fill, [double pen = _pen]) {
    final line = Paint()
      ..color = fill.color
      ..shader = fill.shader
      ..maskFilter = fill.maskFilter
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = pen;
    canvas
      ..drawPath(_runs, fill)
      ..drawPath(_strokes, line)
      ..drawPath(_bars, line..strokeWidth = pen * 0.54);
  }

  /// Flat letters in one colour, as wide as [rect].
  static void paintFlat(Canvas canvas, Rect rect, Color color) =>
      _fit(canvas, rect, () => _letters(canvas, Paint()..color = color));

  /// Letters of opaque glass: a shadow under them, an edge that turns away from
  /// the light, and a wet line where it falls.
  static void paintGlass(
    Canvas canvas,
    Rect rect, {
    required Color color,
    required Color shade,
    required Color shadow,
  }) => _fit(canvas, rect, () {
    canvas
      ..save()
      ..translate(2, 10);
    _letters(
      canvas,
      Paint()
        ..color = shadow.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.restore();

    // The body, painted in its own layer so that the shading stays inside it.
    final bounds = (Offset.zero & box).inflate(20);
    canvas.saveLayer(bounds, Paint());
    _letters(canvas, Paint()..color = shade);
    canvas
      ..saveLayer(bounds, Paint()..blendMode = BlendMode.srcATop)
      ..translate(-3, -5);
    _letters(
      canvas,
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
      _pen - 2,
    );
    canvas
      ..restore()
      ..restore();

    final wet = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..color = Colors.white.withValues(alpha: 0.92);
    final light = Path()
      ..moveTo(10, 114)
      ..quadraticBezierTo(12, 94, 24, 84)
      ..moveTo(73, 98)
      ..quadraticBezierTo(77, 89, 86, 83)
      ..moveTo(163, 120)
      ..quadraticBezierTo(165, 92, 192, 81)
      ..moveTo(297, 62)
      ..lineTo(297, 22)
      ..moveTo(351, 72)
      ..lineTo(351, 46)
      ..moveTo(67, 202)
      ..lineTo(67, 210)
      ..moveTo(300, 247)
      ..lineTo(300, 251);
    canvas.drawPath(light, wet);
  });

  static void _fit(Canvas canvas, Rect rect, ui.VoidCallback draw) {
    canvas
      ..save()
      ..translate(rect.left, rect.top)
      ..scale(rect.width / box.width);
    draw();
    canvas.restore();
  }
}

/// The wordmark as a small flat mark.
class MeltMark extends StatelessWidget {
  const MeltMark({super.key, required this.height, required this.color});

  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(height * Wordmark.aspect, height), painter: _MarkPainter(color));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => Wordmark.paintFlat(canvas, Offset.zero & size, color);

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
