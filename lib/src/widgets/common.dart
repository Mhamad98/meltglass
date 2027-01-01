import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/motion.dart';
import 'text.dart';

/// The height of a control.
enum MeltSize {
  /// 40 logical pixels.
  sm(40, 14),

  /// 48 logical pixels.
  md(48, 16),

  /// 56 logical pixels.
  lg(56, 17),

  /// 72 logical pixels.
  xl(72, 20);

  const MeltSize(this.height, this.fontSize);

  /// Height of the control.
  final double height;

  /// Size of its label before text scaling.
  final double fontSize;
}

/// Tells the glass below it whether it lies on a light or a dark page.
///
/// Without one, the controls follow the platform's brightness. An app with its
/// own theme switch should wrap its content in a [MeltTheme].
class MeltTheme extends InheritedWidget {
  /// Creates a theme for the glass in [child].
  const MeltTheme({super.key, required this.brightness, required super.child});

  /// The brightness of the page behind the glass.
  final Brightness brightness;

  /// The brightness that applies at [context].
  static Brightness brightnessOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MeltTheme>()?.brightness ??
      MediaQuery.platformBrightnessOf(context);

  @override
  bool updateShouldNotify(MeltTheme oldWidget) => brightness != oldWidget.brightness;
}

/// Black or white, whichever reads better on [background].
Color readableOn(Color background) =>
    background.computeLuminance() > 0.42 ? const Color(0xFF111214) : const Color(0xFFFFFFFF);

/// The width of [text] on one line.
double measureLabel(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble();
}

/// What a control says, on one line.
class ControlLabel extends StatelessWidget {
  /// Creates a label.
  const ControlLabel(this.text, {super.key, this.style, this.textAlign = TextAlign.start});

  /// What it says.
  final String text;

  /// How it looks.
  final TextStyle? style;

  /// Which side stays in place when it changes.
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => MeltText(
    text,
    style: style,
    textAlign: textAlign,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
  );
}

/// The strokes a control's mark is made of. Each amount goes from 0 to 1.
class GlyphPainter extends CustomPainter {
  /// Creates a painter that reads its amounts on every paint.
  GlyphPainter({
    required this.read,
    required this.turn,
    required this.mirrored,
    required super.repaint,
  });

  /// The mark on this frame.
  final Glyph Function() read;

  /// Spinner position, in turns.
  final Animation<double> turn;

  /// Whether the arrow points left.
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    final g = read();
    final u = size.shortestSide / 24;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.4 * u;
    Offset at(double x, double y) => Offset(x * u, y * u);

    if (g.arrow > 0.01) {
      canvas.save();
      if (mirrored) {
        canvas
          ..translate(size.width, 0)
          ..scale(-1, 1);
      }
      pen.color = g.color.withValues(alpha: g.color.a * g.arrow.clamp(0, 1));
      final path = Path()
        ..moveTo(at(11.5, 5.5).dx, at(11.5, 5.5).dy)
        ..lineTo(at(18, 12).dx, at(18, 12).dy)
        ..lineTo(at(11.5, 18.5).dx, at(11.5, 18.5).dy);
      if (g.shaft > 0.01) {
        path
          ..moveTo(at(18 - 13 * g.shaft, 12).dx, at(0, 12).dy)
          ..lineTo(at(17.4, 12).dx, at(0, 12).dy);
      }
      if (g.shaft < 1) canvas.translate(-2.4 * u * (1 - g.shaft), 0);
      canvas.drawPath(path, pen);
      canvas.restore();
    }
    if (g.spinner > 0.01) {
      final box = Rect.fromCircle(center: at(12, 12), radius: 8.2 * u);
      pen.color = g.color.withValues(alpha: g.color.a * 0.22 * g.spinner.clamp(0, 1));
      canvas.drawOval(box, pen);
      pen.color = g.color.withValues(alpha: g.color.a * g.spinner.clamp(0, 1));
      // The arc breathes as it turns.
      final t = turn.value * 2 * math.pi;
      canvas.drawArc(box, t * 2, 1.7 + 0.9 * math.sin(t), false, pen);
    }
    if (g.check > 0.01) {
      pen.color = g.color;
      final path = Path()
        ..moveTo(at(5, 12.8).dx, at(5, 12.8).dy)
        ..lineTo(at(10.3, 18).dx, at(10.3, 18).dy)
        ..lineTo(at(19.4, 6.4).dx, at(19.4, 6.4).dy);
      final metric = path.computeMetrics().first;
      canvas.drawPath(metric.extractPath(0, metric.length * g.check.clamp(0, 1)), pen);
    }
  }

  @override
  bool shouldRepaint(GlyphPainter oldDelegate) => true;
}

/// How much of each stroke shows.
class Glyph {
  /// Creates a mark.
  const Glyph({
    required this.color,
    this.arrow = 0,
    this.shaft = 1,
    this.spinner = 0,
    this.check = 0,
  });

  /// Stroke colour.
  final Color color;

  /// Opacity of the arrow.
  final double arrow;

  /// Length of the arrow's shaft; 0 leaves a chevron.
  final double shaft;

  /// Opacity of the spinner.
  final double spinner;

  /// How much of the check has been drawn.
  final double check;
}

/// Springs shared by the controls.
abstract final class Springs {
  /// Following a finger.
  static const drag = MeltSpringSpec(42);

  /// Two bodies flowing into one.
  static const join = MeltSpringSpec(13, 0.72);

  /// One body letting a droplet go: slow, with one small swing.
  static const part = MeltSpringSpec(8, 0.66);

  /// Width following a new label.
  static const fit = MeltSpringSpec(17, 0.82);

  /// Going back home after an early release.
  static const home = MeltSpringSpec(15, 0.7);

  /// Anything that should simply arrive.
  static const calm = MeltSpringSpec(15);

  /// The wobble of a body that was pushed.
  static const wobble = MeltSpringSpec(19, 0.34);

  /// Light fading up and down.
  static const light = MeltSpringSpec(20);
}

/// A ring around the focused control, for people on a keyboard.
class FocusRing extends StatelessWidget {
  /// Creates a ring that shows while [visible].
  const FocusRing({super.key, required this.visible, required this.radius, required this.child});

  /// Whether the ring shows.
  final bool visible;

  /// Corner radius of the control.
  final double radius;

  /// The control.
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(foregroundPainter: visible ? _RingPainter(radius) : null, child: child);
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius((Offset.zero & size).inflate(4), Radius.circular(radius + 4)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = const Color(0xFF3B8CFF),
  );

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => radius != oldDelegate.radius;
}
