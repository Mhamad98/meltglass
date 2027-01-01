import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:meltglass/meltglass.dart';

import 'art.dart';
import 'look.dart';
import 'scenes/showcase.dart';
import 'strings.dart';
import 'wordmark.dart';

/// The first page: the name in molten glass, and clear glass to play with on it.
class HeroPage extends StatefulWidget {
  const HeroPage({super.key});

  @override
  State<HeroPage> createState() => _HeroPageState();
}

class _HeroPageState extends State<HeroPage> {
  static const _pour = Pour(Batch.furnace, seed: 6, canes: 7, twist: 1.2, angle: 0.25);

  final _picture = ValueNotifier<ui.Image?>(null);

  @override
  void dispose() {
    // The picture's owner lets go of it after this.
    WidgetsBinding.instance.addPostFrameCallback((_) => _picture.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Batch.furnace.deep,
        body: LayoutBuilder(
          builder: (context, box) {
            final frame = Frame.of(context, box);
            final size = frame.size;
            final footer =
                frame.safe.bottom +
                (frame.flat
                    ? 118
                    : frame.wide
                    ? 150
                    : 176 + 72 * frame.text);
            final letters = _letters(frame, footer);
            return Stack(
              fit: StackFit.expand,
              children: [
                Baked(
                  id: ('hero', footer.round(), letters),
                  picture: _picture,
                  paint: (canvas, size) {
                    _pour
                        .under([
                          Sheet(
                            0.25,
                            0.5 - (footer - (frame.flat ? 14 : 44)) / size.height,
                            Batch.furnace.deep,
                          ),
                        ])
                        .paint(canvas, size);
                    Wordmark.paintGlass(
                      canvas,
                      letters,
                      color: cream,
                      shade: const Color(0xFFFF9E86),
                      shadow: const Color(0xFF3A0510),
                    );
                  },
                ),
                Semantics(
                  label: 'melt',
                  header: true,
                  child: GlassToy(letters: letters, floor: size.height - footer, on: _picture),
                ),
                PositionedDirectional(
                  top: frame.safe.top + 10,
                  end: frame.side - 8 + frame.safe.right,
                  child: LanguageChip(tint: Batch.furnace.deep),
                ),
                Positioned(
                  left: frame.side + frame.safe.left,
                  right: frame.side + frame.safe.right,
                  bottom: frame.safe.bottom + 24,
                  child: _Footer(frame: frame, words: words),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// As large as the space above the footer allows.
  static Rect _letters(Frame frame, double footer) {
    final size = frame.size;
    final top = frame.safe.top + (frame.flat ? 8 : 56);
    final room = size.height - footer - top - (frame.flat ? 0 : 24);
    final width = math.min(size.width - frame.side * 1.5, room * Wordmark.aspect);
    final height = width / Wordmark.aspect;
    return Rect.fromLTWH((size.width - width) / 2, top + (room - height) * 0.55, width, height);
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.frame, required this.words});

  final Frame frame;
  final Words words;

  @override
  Widget build(BuildContext context) {
    final what = Text(words.what, style: Say.body(cream, size: frame.reading));
    final slide = MeltSlideToConfirm(
      label: words.enter,
      successLabel: words.entering,
      size: MeltSize.xl,
      color: Batch.furnace.colors[0],
      trackColor: Batch.furnace.colors[2],
      resetAfter: const Duration(seconds: 2),
      onConfirm: () async {},
      sweep: MeltSweep(
        colors: const [Color(0xFFFFB300), Color(0xFFFF3D1F), Color(0xFFFF5FA2), Color(0xFFFFF6EA)],
        change: () =>
            Navigator.of(context).push(MeltSweep.route<void>((_) => const ShowcasePage())),
      ),
    );
    if (frame.wide) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: what),
          ),
          const SizedBox(width: 32),
          SizedBox(width: 360, child: slide),
        ],
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [what, const SizedBox(height: 22), slide],
        ),
      ),
    );
  }
}

/// Drops of clear glass that can be taken, thrown and melted together.
///
/// One [MeltSurface] draws them all. Each drop is a pair of springs, so nothing
/// runs once they have come to rest.
class GlassToy extends StatefulWidget {
  const GlassToy({super.key, required this.letters, required this.floor, required this.on});

  /// The lettering they lie on.
  final Rect letters;

  /// The lowest they can go.
  final double floor;

  /// What they lie on, for the web, where glass cannot read the screen.
  final ValueListenable<ui.Image?> on;

  @override
  State<GlassToy> createState() => GlassToyState();
}

class _Drop {
  _Drop(MeltMotion motion, this.home, this.size)
    : x = motion.spring(0, _loose),
      y = motion.spring(0, _loose);

  static const _loose = MeltSpringSpec(9, 0.55);
  static const held = MeltSpringSpec(38, 0.8);

  /// Where it starts, and how large it is, in widths of the lettering.
  final Offset home;
  final double size;
  final MeltSpring x;
  final MeltSpring y;

  Offset get at => Offset(x.value, y.value);
}

/// Where the drops are, and the hand that moves them.
class GlassToyState extends State<GlassToy> with SingleTickerProviderStateMixin {
  /// The middle of each drop, for tests.
  List<Offset> get places => [for (final d in _drops) d.at];

  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final List<_Drop> _drops = [
    _Drop(_motion, const Offset(0.80, 0.43), 0.37),
    _Drop(_motion, const Offset(0.565, 0.60), 0.20),
    _Drop(_motion, const Offset(0.33, 0.69), 0.14),
    _Drop(_motion, const Offset(0.16, 0.09), 0.22),
  ];
  _Drop? _held;
  Offset _grip = Offset.zero;
  bool _placed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    if (!_placed) {
      _placed = true;
      // They arrive as one piece and come apart.
      final start = _spot(_drops.first);
      for (final d in _drops) {
        _motion
          ..jump(d.x, start.dx)
          ..jump(d.y, start.dy);
      }
      _goHome();
    }
  }

  @override
  void didUpdateWidget(GlassToy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.letters != widget.letters) _goHome();
  }

  Offset _spot(_Drop d) {
    final at = widget.letters.topLeft + d.home * widget.letters.width;
    final r = _width(d) / 2;
    return Offset(at.dx, math.max(math.min(at.dy, widget.floor - r), r + 8));
  }

  void _goHome() {
    for (final d in _drops) {
      _send(d, _spot(d), _Drop._loose);
    }
  }

  void _send(_Drop d, Offset to, MeltSpringSpec spec) {
    _motion
      ..to(d.x, to.dx, spec)
      ..to(d.y, to.dy, spec);
  }

  double _width(_Drop d) => d.size * widget.letters.width;

  _Drop? _under(Offset p) {
    for (final d in _drops.reversed) {
      if ((d.at - p).distance < math.max(_width(d) / 2 + 8, 26)) return d;
    }
    return null;
  }

  void _take(Offset p) {
    _held = _under(p);
    _grip = _held == null ? Offset.zero : _held!.at - p;
  }

  void _drag(Offset p) {
    final d = _held;
    if (d != null) _send(d, p + _grip, _Drop.held);
  }

  void _let(Velocity velocity) {
    final d = _held;
    _held = null;
    if (d == null) return;
    final r = _width(d) / 2;
    final width = context.size!.width;
    final to = d.at + velocity.pixelsPerSecond * 0.18;
    _send(
      d,
      Offset(to.dx.clamp(r, width - r), to.dy.clamp(r + 8, math.max(widget.floor - r, r + 8))),
      _Drop._loose,
    );
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  Size _stretched(_Drop d) {
    final w = _width(d);
    final sx = (d.x.velocity.abs() / 4200).clamp(0.0, 0.28);
    final sy = (d.y.velocity.abs() / 4200).clamp(0.0, 0.28);
    return Size(w * (1 + sx - sy * 0.6), w * (1 + sy - sx * 0.6));
  }

  MeltFrame _frame(Size size) {
    final first = _drops.first;
    final body = _stretched(first);
    return MeltFrame(
      body: Rect.fromCenter(center: first.at, width: body.width, height: body.height),
      radius: body.shortestSide / 2,
      melt: widget.letters.width * 0.11,
      backdrop: widget.on.value,
      drops: [for (final d in _drops.skip(1)) MeltDrop(d.at, _stretched(d))],
      material: MeltMaterial.clear().copyWith(
        tint: const Color(0x0AFFB300),
        bend: widget.letters.width * 0.085,
        bevel: 0.5,
        split: 0.22,
        zoom: 1.12,
        rim: 1,
        sheen: 0.4,
        shade: 0.16,
        shadow: 0.32,
        shadowDrop: 12,
        shadowSoftness: 18,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: Words.of(context).toy,
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        // Only takes the touches that land on a drop.
        _DropRecognizer: GestureRecognizerFactoryWithHandlers<_DropRecognizer>(
          () => _DropRecognizer((p) => _under(p) != null),
          (r) => r
            ..onStart = ((e) => _take(e.localPosition))
            ..onUpdate = ((e) => _drag(e.localPosition))
            ..onEnd = ((e) => _let(e.velocity))
            ..onCancel = (() => _let(Velocity.zero)),
        ),
      },
      child: MeltSurface(
        repaint: Listenable.merge([_motion, widget.on]),
        frame: _frame,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _DropRecognizer extends PanGestureRecognizer {
  _DropRecognizer(this.hits);
  final bool Function(Offset local) hits;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      hits(event.localPosition) && super.isPointerAllowed(event);
}
