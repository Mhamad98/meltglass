import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import '../look.dart';
import '../strings.dart';
import 'landscape.dart';
import 'showcase.dart';

/// One view, twice. The button lets the sun go down, and the sweep opens from it.
class EveningScene extends StatefulWidget {
  const EveningScene(this.place, {super.key});

  final Place place;

  @override
  State<EveningScene> createState() => EveningSceneState();
}

/// Public so that the screenshots can go straight to the night.
class EveningSceneState extends State<EveningScene> with AutomaticKeepAliveClientMixin {
  bool _night = false;

  @override
  bool get wantKeepAlive => true;

  Landscape get _view => _night ? Landscape.dark : Landscape.day;

  static double _clock(Frame frame) => frame.wide
      ? frame.size.height * (frame.flat ? 0.27 : 0.3)
      : (frame.size.width * 0.345).clamp(0.0, frame.size.height * 0.2);

  /// How far down the words in the sky reach.
  static double _wordsEnd(Frame frame) =>
      frame.inset.top + _clock(frame) + frame.reading * 1.4 * frame.text;

  void turn() => setState(() => _night = !_night);

  void _sweep() {
    final box = context.findRenderObject()! as RenderBox;
    var at = _view.centre(box.size, _wordsEnd(widget.place.frame));
    if (Directionality.of(context) == TextDirection.rtl) at = Offset(box.size.width - at.dx, at.dy);
    MeltStage.of(context).sweep(
      MeltSweep(
        colors: _night
            ? const [Color(0xFFFFF1C9), Color(0xFFFFC73B), Color(0xFFFF6A4D), Color(0xFFF2566B)]
            : const [Color(0xFFFFC73B), Color(0xFFFF6A4D), Color(0xFF2C7A76), Color(0xFF07293A)],
        change: turn,
      ),
      at: box.localToGlobal(at),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final words = Words.of(context);
    final frame = widget.place.frame;
    final view = _view;
    final end = _wordsEnd(frame);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.place.art(context, (
          'evening',
          _night,
          end.round(),
        ), (canvas, size) => view.paint(canvas, size, end + widget.place.hidden)),
        Padding(
          padding: frame.inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  words.clock(_night),
                  textScaler: TextScaler.noScaling,
                  style: Say.big(context, _clock(frame), view.ink).copyWith(
                    height: 1,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                words.weather(_night),
                style: Say.body(view.ink, size: frame.reading, strong: true),
              ),
              const Spacer(),
              Align(
                alignment: frame.wide ? AlignmentDirectional.centerStart : Alignment.center,
                child: MeltTheme(
                  brightness: Brightness.dark,
                  child: MeltActionButton(
                    key: ValueKey(_night),
                    label: _night ? words.goodMorning : words.goodNight,
                    size: frame.flat ? MeltSize.lg : MeltSize.xl,
                    color: _night ? const Color(0xFFFFC73B) : null,
                    onAction: _sweep,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
