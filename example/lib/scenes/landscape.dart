import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Zagros, ridge behind ridge, with a village of flat roofs on the last one.
/// The same hills by day and by night.
class Landscape {
  const Landscape._({
    required this.night,
    required this.sky,
    required this.ridges,
    required this.light,
    required this.walls,
    required this.ink,
  });

  final bool night;

  /// From the top of the sky down to the horizon.
  final List<Color> sky;

  /// From the farthest ridge to the nearest.
  final List<Color> ridges;

  /// The sun or the moon.
  final Color light;
  final Color walls;

  /// For the words in the sky.
  final Color ink;

  static const day = Landscape._(
    night: false,
    sky: [Color(0xFFFFC73B), Color(0xFFFF9A3D), Color(0xFFFF6A4D), Color(0xFFFF7E8A)],
    ridges: [
      Color(0xFFF2566B),
      Color(0xFFD13A63),
      Color(0xFFA02457),
      Color(0xFF6B1646),
      Color(0xFF3A0E2E),
    ],
    light: Color(0xFFFFF1C9),
    walls: Color(0xFF8E2B4C),
    ink: Color(0xFF3A0E2E),
  );

  static const dark = Landscape._(
    night: true,
    sky: [Color(0xFF04141F), Color(0xFF07293A), Color(0xFF0E4A55), Color(0xFF2C7A76)],
    ridges: [
      Color(0xFF1F6266),
      Color(0xFF14494F),
      Color(0xFF0C343C),
      Color(0xFF07232B),
      Color(0xFF04151C),
    ],
    light: Color(0xFFFFF6DC),
    walls: Color(0xFF0D2E36),
    ink: Color(0xFFFFF6EA),
  );

  /// Where the sun stands, and the moon after it. On a tall screen the moon stays
  /// below [words], the foot of what is written in the sky.
  Offset centre(Size size, double words) {
    final wide = size.width > size.height;
    final y = size.height * (wide ? (night ? 0.32 : 0.46) : (night ? 0.42 : 0.52));
    return Offset(
      size.width * (wide ? 0.70 : (night ? 0.68 : 0.56)),
      night && !wide ? math.max(y, words + 24 + _radius(size)) : y,
    );
  }

  double _radius(Size size) => size.shortestSide * (night ? 0.13 : 0.31);

  static double _hash(double n) {
    final v = math.sin(n * 127.1 + 11.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  static double _noise(double x) {
    final i = x.floorToDouble();
    final f = x - i;
    final t = f * f * (3 - 2 * f);
    return _hash(i) * (1 - t) + _hash(i + 1) * t;
  }

  /// Height of ridge [k] at [x], both as shares of the picture.
  double _ridge(int k, double x) {
    final seed = k * 37.0 + 4;
    final rough = 1 - k * 0.13;
    var h = 0.0;
    var amp = 1.0;
    var f = 2.1 + k * 0.5;
    for (var o = 0; o < 4; o++) {
      // Folded noise makes the sharp crests, plain noise the slopes.
      final n = _noise(x * f + seed * (o + 1));
      h += amp * (o == 0 ? n : (1 - (2 * n - 1).abs() - 0.5) * rough);
      amp *= 0.42;
      f *= 2.3;
    }
    return h;
  }

  static const _bases = [0.56, 0.635, 0.71, 0.785, 0.845];
  static const _lowBases = [0.62, 0.68, 0.74, 0.80, 0.85];

  Path _hill(Size size, int k) {
    final unit = size.longestSide;
    // On a phone held sideways the hills are lower, clear of the words.
    final low = size.height < 540;
    final base = size.height * (low ? _lowBases : _bases)[k];
    final tall = (low ? size.height * 0.2 : unit * 0.125) * (1 - 0.096 * k);
    // Past both sides, so that the lit edge never shows there.
    final path = Path()..moveTo(-24, size.height);
    for (var x = -24.0; x <= size.width + 24; x += 3) {
      path.lineTo(x, base + tall * 0.5 - tall * _ridge(k, x / unit));
    }
    return path
      ..lineTo(size.width + 24, size.height)
      ..close();
  }

  void paint(Canvas canvas, Size size, double words) {
    final all = Offset.zero & size;
    final at = centre(size, words);
    final r = _radius(size);
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: const Alignment(0, 0.35),
          colors: sky,
        ).createShader(all),
    );
    if (night) _stars(canvas, size);
    _glow(canvas, at, r);
    _disc(canvas, at, r);
    for (var k = 0; k < ridges.length; k++) {
      final hill = _hill(size, k);
      final next = k + 1 < ridges.length ? ridges[k + 1] : ridges[k];
      if (k == ridges.length - 1) _village(canvas, size);
      canvas
        // Each ridge stands in front of the last like a sheet of glass.
        ..drawPath(
          hill,
          Paint()
            ..color = next.withValues(alpha: 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        )
        ..drawPath(
          hill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [ridges[k], Color.lerp(ridges[k], next, 0.55)!],
            ).createShader(hill.getBounds()),
        )
        ..save()
        ..clipPath(hill)
        ..translate(0, 7)
        ..drawPath(
          hill,
          Paint()
            ..color = Color.lerp(ridges[k], light, night ? 0.3 : 0.5)!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
        )
        ..restore();
    }
  }

  void _glow(Canvas canvas, Offset at, double r) {
    final glow = Rect.fromCircle(center: at, radius: r * (night ? 4 : 2.1));
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            light.withValues(alpha: night ? 0.34 : 0.6),
            light.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
  }

  void _disc(Canvas canvas, Offset at, double r) {
    final disc = Rect.fromCircle(center: at, radius: r);
    canvas
      ..drawOval(
        disc,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.4),
            radius: 1.2,
            colors: night
                ? const [Color(0xFFFFFFFF), Color(0xFFFFF6DC), Color(0xFFBFD8CF)]
                : const [Color(0xFFFFFFFF), Color(0xFFFFF1C9), Color(0xFFFFC55E)],
            stops: const [0, 0.5, 1],
          ).createShader(disc),
      )
      ..drawArc(
        disc.deflate(r * 0.12),
        3.4,
        1.1,
        false,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * 0.05
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.012),
      );
  }

  void _stars(Canvas canvas, Size size) {
    final dot = Paint();
    final count = (size.width * size.height / 3600).clamp(60, 320).round();
    for (var i = 0; i < count; i++) {
      final x = _hash(i * 1.7) * size.width;
      final y = math.pow(_hash(i * 3.1 + 9), 1.4) * size.height * 0.56;
      final big = _hash(i * 5.3);
      dot.color = Color.fromRGBO(255, 248, 226, 0.25 + 0.75 * _hash(i * 7.9));
      canvas.drawCircle(Offset(x, y), 0.5 + big * big * 1.5, dot);
    }
  }

  /// Houses stepped up the slope, each on the roof of the one below.
  void _village(Canvas canvas, Size size) {
    final unit = size.shortestSide / 393 * (size.width > size.height ? 0.9 : 1);
    final foot = size.height * (size.width > size.height ? 0.84 : 0.825);
    const rows = [5, 7, 8, 6];
    final left = size.width > size.height ? size.width * 0.56 : size.width * 0.04;
    final lamp = Paint()..color = night ? const Color(0xFFFFC25A) : const Color(0xFF4A1136);
    final halo = Paint()
      ..color = const Color(0x80FF9E2C)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * unit);
    for (var row = 0; row < rows.length; row++) {
      var x = left + (_hash(row * 9.1) * 26 + (3 - row) * 20) * unit;
      final y = foot - (rows.length - 1 - row) * 23 * unit;
      for (var i = 0; i < rows[row]; i++) {
        final n = row * 31.0 + i;
        final w = (30 + 22 * _hash(n + 0.3)) * unit;
        final h = (25 + 9 * _hash(n + 0.7)) * unit;
        final house = Rect.fromLTWH(x, y - h, w, h + 30 * unit);
        final wall = Color.lerp(walls, ridges[3], 0.55 * _hash(n + 0.1))!;
        canvas
          ..drawRect(house, Paint()..color = wall)
          ..drawRect(
            Rect.fromLTWH(x - 1.5 * unit, y - h - 2.5 * unit, w + 3 * unit, 3.5 * unit),
            Paint()..color = Color.lerp(wall, light, night ? 0.16 : 0.42)!,
          );
        final windows = w > 42 * unit ? 2 : 1;
        for (var k = 0; k < windows; k++) {
          final pane = Rect.fromLTWH(
            x + w * (windows == 1 ? 0.4 : 0.22 + 0.4 * k),
            y - h + 8 * unit,
            6 * unit,
            8.5 * unit,
          );
          final lit = !night || _hash(n * 2.3 + k) > 0.28;
          if (night && lit) canvas.drawRect(pane.inflate(2 * unit), halo);
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              pane,
              topLeft: Radius.circular(3 * unit),
              topRight: Radius.circular(3 * unit),
            ),
            lit ? lamp : (Paint()..color = ridges[4]),
          );
        }
        x += w + 1.5 * unit;
      }
    }
  }
}
