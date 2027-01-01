import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';
import 'showcase.dart';

const _batch = Batch.dusk;

/// A room that gets as bright as its lamp.
class HomeScene extends StatefulWidget {
  const HomeScene(this.place, {super.key});

  final Place place;

  @override
  State<HomeScene> createState() => _HomeSceneState();
}

class _HomeSceneState extends State<HomeScene> with AutomaticKeepAliveClientMixin {
  int _room = 0;
  final List<bool> _on = [true, false, true];
  final List<double> _light = [0.7, 0.4, 1];
  bool _doorOpen = true;
  final TextEditingController _query = TextEditingController();

  static const _walls = [
    Pour(_batch, seed: 31, canes: 8, twist: 1.2, angle: 0.91),
    Pour(_batch, seed: 24, canes: 9, twist: 1.15, angle: 0.47),
    Pour(_batch, seed: 46, canes: 7, twist: 1.4, angle: 0.25),
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _find(String text, Words words) {
    final wanted = text.trim().toLowerCase();
    if (wanted.isEmpty) return;
    final found = words.rooms.indexWhere((r) => r.toLowerCase().contains(wanted));
    if (found >= 0) setState(() => _room = found);
  }

  void _shutDoor(BuildContext context, Words words) {
    setState(() => _doorOpen = false);
    MeltToast.show(
      context,
      words.doorShut,
      icon: const Icon(Icons.lock_rounded),
      action: MeltToastAction(words.openDoor, () {
        if (mounted) setState(() => _doorOpen = true);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final words = Words.of(context);
    final frame = widget.place.frame;
    final on = _on[_room];
    final light = _light[_room];
    final roomy = frame.roomy;
    final step = frame.flat ? 2.0 : 10.0;
    final titleSize = (frame.wide ? (frame.flat ? 72.0 : 76.0) : 50.0) * frame.grow;
    final row = math.max(48.0, 24 * frame.text + 16);

    final controls = <Widget>[
      MeltMenu(
        label: words.allRooms,
        align: AlignmentDirectional.centerStart,
        side: frame.flat ? MeltPopoverSide.below : MeltPopoverSide.above,
        items: [
          for (final (i, name) in words.rooms.indexed)
            MeltMenuItem(
              label: name,
              checked: i == _room,
              onPressed: () {
                _query.clear();
                setState(() => _room = i);
              },
            ),
        ],
        builder: (context, menu) => Semantics(
          container: true,
          button: true,
          hint: words.allRooms,
          child: InkWell(
            onTap: menu.toggle,
            borderRadius: BorderRadius.circular(16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                children: [
                  MeltText(
                    words.rooms[_room],
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: Say.big(context, titleSize, cream),
                  ),
                  SizedBox(width: titleSize * 0.16),
                  AnimatedRotation(
                    turns: menu.isOpen ? 0.5 : 0,
                    duration: brief(context, 260),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _batch.colors[2],
                      size: titleSize * 0.7,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      SizedBox(height: step),
      SizedBox(
        height: row,
        child: Row(
          children: [
            Expanded(
              child: MeltText(
                words.lampIs(on),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Say.body(cream, size: frame.reading, strong: true),
              ),
            ),
            MeltSwitch(
              value: on,
              label: words.lamp,
              size: MeltSize.md,
              color: _batch.colors[1],
              onChanged: (v) => setState(() => _on[_room] = v),
            ),
          ],
        ),
      ),
      MeltSlider(
        value: light,
        min: 0.1,
        label: words.light,
        format: words.percent,
        color: _batch.colors[2],
        onChanged: (v) => setState(() {
          _light[_room] = v;
          _on[_room] = true;
        }),
      ),
      SizedBox(height: step + (roomy ? 8 : 2)),
      Row(
        children: [
          Expanded(
            child: MeltSearch(
              label: words.search,
              placeholder: words.findRoom,
              clearLabel: words.clear,
              controller: _query,
              onChanged: (text) => _find(text, words),
            ),
          ),
          const SizedBox(width: 12),
          MeltPopover(
            label: words.news,
            side: MeltPopoverSide.above,
            align: AlignmentDirectional.centerEnd,
            popover: (context, popover) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_doorOpen ? words.doorOpen : words.noNews),
                  if (_doorOpen) ...[
                    const SizedBox(height: 12),
                    MeltButtonGroup(
                      items: [
                        MeltGroupItem(
                          label: words.shutDoor,
                          color: _batch.colors[1],
                          onPressed: () {
                            popover.close();
                            _shutDoor(this.context, words);
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            builder: (context, popover) => MeltBadge(
              count: _doorOpen ? 1 : 0,
              format: (n) => words.digits('$n'),
              color: const Color(0xFFF0352B),
              offset: const Offset(-3, 3),
              child: MeltButtonGroup(
                items: [
                  MeltGroupItem(
                    label: words.news,
                    icon: const Icon(Icons.notifications_rounded),
                    onPressed: popover.toggle,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ];

    final content = titleSize * 1.15 + step * 2 + row + (roomy ? 8 : 2) + 48 * 2;
    final tall = content + frame.safe.bottom + 28 + 34 * frame.grow;
    final left = (frame.size.height - frame.inset.vertical - content) / 2;
    return _AboveKeyboard(
      under: frame.inset.bottom + (frame.wide ? math.max(left, 0) : 0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: brief(context, 420),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: KeyedSubtree(
              key: ValueKey(_room),
              child: widget.place.glass(
                context,
                _walls[_room],
                sheet: _batch.deep,
                tall: tall,
                wide: frame.flat ? 0.46 : 0.5,
              ),
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(end: on ? light : 0),
            duration: brief(context, 300),
            curve: Curves.easeOut,
            builder: (context, light, _) => CustomPaint(
              painter: _Lamp(
                light,
                frame,
                free: frame.wide ? frame.size.height : frame.size.height - tall,
                rtl: Directionality.of(context) == TextDirection.rtl,
              ),
            ),
          ),
          Padding(
            padding: frame.inset,
            child: frame.wide
                ? Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: controls,
                        ),
                      ),
                      SizedBox(width: frame.size.width * (frame.flat ? 0.08 : 0.12)),
                      const Expanded(child: SizedBox()),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const Spacer(), ...controls],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Moves the page up as far as the keyboard would cover the field.
class _AboveKeyboard extends StatelessWidget {
  const _AboveKeyboard({required this.under, required this.child});

  /// How much room there is under the field.
  final double under;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final covered = MediaQuery.viewInsetsOf(context).bottom + 14 - under;
    return Transform.translate(offset: Offset(0, -math.max(covered, 0.0)), child: child);
  }
}

/// The dark of the room, and the lamp that drives it out.
class _Lamp extends CustomPainter {
  const _Lamp(this.light, this.frame, {required this.free, required this.rtl});

  final double light;
  final Frame frame;

  /// How much of the height the words leave.
  final double free;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final top = frame.safe.top + (frame.flat ? 0 : 30);
    final room = free - top;
    final w = math.min(room * 0.62, size.width * (frame.wide ? 0.24 : 0.5));
    final x = frame.wide ? size.width * (rtl ? 0.25 : 0.75) : size.width / 2;
    final h = w * 0.62;
    final y = top + math.max((room - h) * (frame.wide ? 0.36 : 0.34), h * 0.2);
    final bulb = Offset(x, y + h * 0.98);

    // Night lies over everything, and least of all where the lamp hangs.
    final night = const Color(0xFF12062B);
    final reach = size.longestSide * 0.9;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            night.withValues(alpha: 0.8 * (1 - light)),
            night.withValues(alpha: 0.84 * (1 - light * 0.72)),
          ],
          stops: const [0.1, 0.9],
        ).createShader(Rect.fromCircle(center: bulb, radius: reach)),
    );
    if (light > 0.01) {
      final glow = Rect.fromCircle(center: bulb, radius: w * (1.1 + 0.9 * light));
      canvas.drawOval(
        glow,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD58A).withValues(alpha: 0.75 * light),
              const Color(0xFFFF9A4D).withValues(alpha: 0.24 * light),
              const Color(0x00FF7A3D),
            ],
            stops: const [0, 0.4, 1],
          ).createShader(glow),
      );
    }

    canvas.drawLine(
      Offset(x, 0),
      Offset(x, y),
      Paint()
        ..color = const Color(0xFF0E0522)
        ..strokeWidth = math.max(w * 0.016, 2),
    );

    // The bulb, half hidden in the shade.
    canvas.drawCircle(
      bulb - Offset(0, h * 0.06),
      w * 0.13,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF6C5A86),
          const Color(0xFFFFF7DF),
          math.min(light * 2, 1),
        )!,
    );

    // The shade runs: its rim drips like everything else here.
    Offset at(double u, double v) => Offset(x + (u - 0.5) * w, y + v * h);
    final shade = Path()..moveTo(at(0.44, 0).dx, at(0.44, 0).dy);
    void curve(double a, double b, double c, double d, double e, double f) {
      final p = at(a, b), q = at(c, d), r = at(e, f);
      shade.cubicTo(p.dx, p.dy, q.dx, q.dy, r.dx, r.dy);
    }

    curve(0.46, -0.1, 0.54, -0.1, 0.56, 0);
    curve(0.6, 0.16, 0.98, 0.26, 1, 0.84);
    curve(1, 0.94, 0.93, 0.94, 0.92, 0.86);
    curve(0.91, 0.8, 0.86, 0.8, 0.855, 0.88);
    curve(0.85, 1.22, 0.74, 1.22, 0.74, 0.9);
    curve(0.735, 0.82, 0.68, 0.82, 0.67, 0.88);
    curve(0.66, 0.98, 0.58, 0.98, 0.57, 0.88);
    curve(0.55, 0.8, 0.4, 0.8, 0.39, 0.89);
    curve(0.385, 1.06, 0.29, 1.06, 0.285, 0.89);
    curve(0.28, 0.81, 0.21, 0.81, 0.2, 0.89);
    curve(0.195, 1.38, 0.09, 1.38, 0.085, 0.9);
    curve(0.07, 0.94, 0, 0.94, 0, 0.84);
    curve(0.02, 0.26, 0.4, 0.16, 0.44, 0);
    shade.close();
    final box = Rect.fromLTWH(x - w / 2, y - h * 0.1, w, h * 1.5);
    Color lit(Color dark, Color bright) => Color.lerp(dark, bright, math.min(0.25 + light, 1))!;
    canvas
      ..drawShadow(shade, const Color(0xFF000000), 10, true)
      ..drawPath(
        shade,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              lit(const Color(0xFF4A2A66), const Color(0xFFFF7A3D)),
              lit(const Color(0xFF5B3A78), const Color(0xFFFFB054)),
              lit(const Color(0xFF7B5A98), const Color(0xFFFFF1CF)),
            ],
            stops: const [0, 0.38, 0.78],
          ).createShader(box),
      )
      ..save()
      ..clipPath(shade);
    // Light along the left shoulder, as on everything that is wet.
    final shine = Path()..moveTo(at(0.4, 0.16).dx, at(0.4, 0.16).dy);
    final a = at(0.16, 0.3), b = at(0.09, 0.46), c = at(0.075, 0.7);
    shine.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    canvas
      ..drawPath(
        shine,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.032
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.006)
          ..color = Colors.white.withValues(alpha: 0.3 + 0.5 * light),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Lamp old) =>
      light != old.light || free != old.free || rtl != old.rtl || frame.size != old.frame.size;
}
