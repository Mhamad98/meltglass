import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';

/// The ticket itself: cut, perforated, and loose enough to be tilted by hand.
class TicketObject extends StatefulWidget {
  const TicketObject({super.key});

  static const size = Size(300, 452);

  /// Where the stub begins.
  static const tear = 288.0;

  @override
  State<TicketObject> createState() => _TicketObjectState();
}

class _TicketObjectState extends State<TicketObject> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltSpring _tilt = _motion.spring(0, const MeltSpringSpec(11, 0.32));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _lean(double x) => _motion.to(
    _tilt,
    (x / TicketObject.size.width * 2 - 1).clamp(-1.0, 1.0),
    const MeltSpringSpec(20, 0.8),
  );

  void _rest() => _motion.to(_tilt, 0, const MeltSpringSpec(11, 0.32));

  @override
  Widget build(BuildContext context) => Semantics(
    label: Words.of(context).ticketHint,
    excludeSemantics: true,
    child: MouseRegion(
      onHover: (e) => _lean(e.localPosition.dx),
      onExit: (_) => _rest(),
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => _lean(d.localPosition.dx),
        onHorizontalDragEnd: (_) => _rest(),
        onHorizontalDragCancel: _rest,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: ListenableBuilder(
            listenable: _motion,
            builder: (context, child) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0011)
                ..rotateZ(-0.045 + _tilt.value * 0.02)
                ..rotateY(_tilt.value * -0.5),
              child: CustomPaint(
                painter: const _Shadow(),
                foregroundPainter: _Gloss(_tilt.value),
                child: child,
              ),
            ),
            child: SizedBox.fromSize(
              size: TicketObject.size,
              child: const ClipPath(clipper: _Cut(), child: _Print()),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Round corners, and a bite on either side where the stub tears off.
class _Cut extends CustomClipper<Path> {
  const _Cut();

  @override
  Path getClip(Size size) {
    final bite = Path();
    for (final x in [0.0, size.width]) {
      bite.addOval(Rect.fromCircle(center: Offset(x, TicketObject.tear), radius: 13));
    }
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22))),
      bite,
    );
  }

  @override
  bool shouldReclip(_Cut old) => false;
}

class _Shadow extends CustomPainter {
  const _Shadow();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    const _Cut().getClip(size).shift(const Offset(0, 16)),
    Paint()
      ..color = const Color(0x8C020822)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
  );

  @override
  bool shouldRepaint(_Shadow old) => false;
}

/// Light that slides over the print as it tilts.
class _Gloss extends CustomPainter {
  const _Gloss(this.tilt);

  final double tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final at = 0.5 + tilt * 0.9;
    canvas
      ..save()
      ..clipPath(const _Cut().getClip(size))
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: const Alignment(-1, -0.7),
            end: const Alignment(1, 0.7),
            colors: [
              const Color(0x00FFFFFF),
              Color.fromRGBO(255, 255, 255, 0.10 + 0.35 * tilt.abs()),
              const Color(0x00FFFFFF),
            ],
            stops: [at - 0.22, at, at + 0.22],
          ).createShader(Offset.zero & size),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Gloss old) => old.tilt != tilt;
}

class _Print extends StatelessWidget {
  const _Print();

  static const _pour = Pour(
    Batch.lagoon,
    seed: 24,
    canes: 9,
    twist: 1.1,
    angle: 0.9,
    sheets: [Sheet(0.25, 0.10, Color(0xFF1238E6))],
  );

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    final ink = Batch.lagoon.deep;
    Widget fact(String name, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: Say.body(ink.withValues(alpha: 0.75), size: 12.5).copyWith(height: 1.3)),
        Text(
          words.digits(value),
          style: Say.big(context, 25, ink).copyWith(
            height: 1.15,
            letterSpacing: 0,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    return MediaQuery.withNoTextScaling(
      child: ColoredBox(
        color: Batch.lagoon.pale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: TicketObject.tear - 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Baked(id: 'ticket', paint: _pour.paint),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(22, 20, 22, 22),
                    child: Align(
                      alignment: AlignmentDirectional.bottomStart,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            child: Text(
                              words.concertLine,
                              maxLines: 1,
                              style: Say.big(context, 47, Colors.white),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(words.day, style: Say.body(Colors.white, size: 15)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            CustomPaint(size: const Size(double.infinity, 2), painter: _Perforation(ink)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        fact(words.doors, words.ticketTime),
                        fact(words.gate, '4'),
                        fact(words.row, '7'),
                        fact(words.seat, '21'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: CustomPaint(size: Size.infinite, painter: _Barcode(ink)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Perforation extends CustomPainter {
  const _Perforation(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = ink.withValues(alpha: 0.5);
    for (var x = 20.0; x < size.width - 18; x += 8) {
      canvas.drawCircle(Offset(x, 1), 1.4, dot);
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => false;
}

class _Barcode extends CustomPainter {
  const _Barcode(this.ink);
  final Color ink;

  // Widths of bar, gap, bar, gap… as on a real label. It is only a drawing.
  static const _code = '211232311141212113223121121422113212312211413121221231411213221123112';

  @override
  void paint(Canvas canvas, Size size) {
    final units = _code.split('').fold(0, (sum, c) => sum + int.parse(c));
    final unit = size.width / units;
    final bar = Paint()..color = ink;
    var x = 0.0;
    for (var i = 0; i < _code.length; i++) {
      final w = int.parse(_code[i]) * unit;
      if (i.isEven) canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), bar);
      x += w;
    }
  }

  @override
  bool shouldRepaint(_Barcode old) => false;
}
