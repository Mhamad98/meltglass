import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';
import 'showcase.dart';
import 'ticket_object.dart';

const _batch = Batch.lagoon;
final _lime = _batch.colors[4];

const _wave = [Color(0xFFC9F23B), Color(0xFF19D3C5), Color(0xFF1238E6), Color(0xFFDFF6FF)];

/// A concert poster. Sliding buys a ticket, and the sweep brings it.
class TicketScene extends StatefulWidget {
  const TicketScene(this.place, {super.key});

  final Place place;

  @override
  State<TicketScene> createState() => TicketSceneState();
}

/// Public so that the screenshots can go straight to the ticket.
class TicketSceneState extends State<TicketScene> with AutomaticKeepAliveClientMixin {
  bool _bought = false;

  @override
  bool get wantKeepAlive => true;

  void turn(bool bought) => setState(() => _bought = bought);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _bought
        ? _Bought(widget.place, onBack: () => turn(false))
        : _Poster(widget.place, onBuy: () => turn(true));
  }
}

class _Poster extends StatelessWidget {
  const _Poster(this.place, {required this.onBuy});

  final Place place;
  final VoidCallback onBuy;

  static const _pour = Pour(_batch, seed: 32, canes: 9, twist: 1.4, angle: 0.47);

  static const _moonGlass = Pour(
    Batch(
      [
        Color(0xFFE9F8FF),
        Color(0xFFFFFFFF),
        Color(0xFFCDEBFA),
        Color(0xFFF6FCFF),
        Color(0xFFDDF3FF),
      ],
      deep: Color(0xFF9CCBEA),
      pale: Color(0xFFFFFFFF),
    ),
    seed: 6,
    canes: 2,
    twist: 0.7,
    angle: 0.9,
  );

  /// A full moon over the water.
  void _moon(Canvas canvas, Size size) {
    final wide = size.width > size.height;
    final r = size.shortestSide * (wide ? 0.19 : 0.2);
    final at = Offset(size.width * (wide ? 0.72 : 0.5), size.height * (wide ? 0.46 : 0.27));
    final disc = Rect.fromCircle(center: at, radius: r);
    canvas.drawCircle(
      at.translate(0, r * 0.16),
      r,
      Paint()
        ..color = _batch.deep.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.16),
    );
    // The moon is blown from the palest canes of the batch.
    canvas
      ..save()
      ..clipPath(Path()..addOval(disc))
      ..translate(disc.left, disc.top);
    _moonGlass.paint(canvas, disc.size);
    canvas
      ..restore()
      ..drawCircle(
        at,
        r,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.3, -0.4),
            radius: 1.15,
            colors: [Color(0x66FFFFFF), Color(0x00FFFFFF), Color(0xCC1B4F9C)],
            stops: [0, 0.45, 1],
          ).createShader(disc),
      )
      ..drawArc(
        disc.deflate(r * 0.13),
        3.5,
        1.1,
        false,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * 0.06
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.012),
      );
  }

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    final frame = place.frame;
    final size = frame.size;
    final title = frame.wide
        ? size.height * (frame.flat ? 0.17 : 0.2)
        : (size.height * 0.135).clamp(0.0, size.width * 0.285);
    final details = Say.body(_batch.pale, size: frame.reading);
    return Stack(
      fit: StackFit.expand,
      children: [
        place.glass(
          context,
          _pour,
          sheet: _batch.deep,
          tall: title * 1.95 + 84 + (words.kurdish ? 82 : 58) * frame.text + 26 + frame.safe.bottom,
          over: _moon,
        ),
        Padding(
          padding: frame.inset,
          child: _Side(
            frame: frame,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  words.concert,
                  textScaler: TextScaler.noScaling,
                  style: Say.big(context, title, Colors.white),
                ),
              ),
              SizedBox(height: frame.flat ? 8 : 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text('${words.concertWhat}\n${words.concertWhen}', style: details),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    words.price,
                    textScaler: TextScaler.noScaling,
                    style: Say.big(
                      context,
                      34 * frame.grow.clamp(0.8, 1.3),
                      _lime,
                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              SizedBox(height: frame.flat ? 12 : 22),
              MeltSlideToConfirm(
                label: words.buy,
                pendingLabel: words.buying,
                successLabel: words.bought,
                size: frame.flat ? MeltSize.lg : MeltSize.xl,
                color: _batch.colors[1],
                trackColor: _lime,
                hint: false,
                onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 1100)),
                sweep: MeltSweep(colors: _wave, change: onBuy),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Words and controls: at the foot of a tall screen, beside the art on a wide one.
class _Side extends StatelessWidget {
  const _Side({required this.frame, required this.children});

  final Frame frame;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: frame.wide ? AlignmentDirectional.centerStart : Alignment.bottomCenter,
    child: SizedBox(
      width: frame.wide ? frame.size.width * 0.42 - frame.side : double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _Bought extends StatelessWidget {
  const _Bought(this.place, {required this.onBack});

  final Place place;
  final VoidCallback onBack;

  static const _pour = Pour(_batch, seed: 27, canes: 8, twist: 0.9, angle: 0.47);

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    final frame = place.frame;
    final line = (frame.wide ? 64 : 50) * frame.grow;
    final title = Text(
      words.yours,
      textAlign: TextAlign.start,
      textScaler: TextScaler.noScaling,
      style: Say.big(context, line, Colors.white),
    );
    final actions = [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: MeltActionButton(
          label: words.wallet,
          pendingLabel: words.addingWallet,
          successLabel: words.inWallet,
          size: MeltSize.lg,
          color: _lime,
          onAction: () => Future<void>.delayed(const Duration(milliseconds: 1200)),
        ),
      ),
      const SizedBox(height: 6),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: QuietButton(words.backToPoster, color: _batch.pale, onTap: onBack),
      ),
    ];
    const ticket = FittedBox(child: TicketObject());
    return Stack(
      fit: StackFit.expand,
      children: [
        place.glass(
          context,
          _pour,
          sheet: _batch.deep,
          tall: line * 1.95 + 176 + frame.safe.bottom,
        ),
        Padding(
          padding: frame.inset.add(EdgeInsets.only(top: frame.flat ? 0 : 8)),
          child: frame.wide
              ? Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(fit: BoxFit.scaleDown, child: title),
                          SizedBox(height: frame.flat ? 20 : 36),
                          ...actions,
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    const Expanded(flex: 6, child: Center(child: ticket)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: ticket),
                    SizedBox(height: 20 * frame.grow),
                    title,
                    SizedBox(height: 18 * frame.grow),
                    ...actions,
                  ],
                ),
        ),
      ],
    );
  }
}
