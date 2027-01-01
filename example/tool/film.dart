import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';
import 'package:meltglass_example/art.dart';

/// Loads a font file under a name of its own.
Future<void> loadFont(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  await (FontLoader(
    family,
  )..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())))).load();
}

Future<void> loadFonts() async {
  for (final family in ['CupertinoSystemDisplay', 'CupertinoSystemText']) {
    await loadFont(family, '/System/Library/Fonts/SFNS.ttf');
  }
  await loadFont('Arabic', '/System/Library/Fonts/SFArabic.ttf');
  await loadFont('Menlo', '/System/Library/Fonts/SFNSMono.ttf');
  await loadFont(
    'MaterialIcons',
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
}

/// Films widgets frame by frame: every frame is as far from the last one as it is on
/// a screen, however long it takes to draw.
class Film {
  Film(this.tester, this.size, this.ratio, {this.fps = 60, this.from = 0, this.to = 1 << 30});

  final WidgetTester tester;
  final Size size;
  final double ratio;
  final int fps;

  /// Only the frames between these are drawn; the others only happen.
  final int from, to;

  final _key = GlobalKey();
  final _hand = ValueNotifier<(Offset, double)>((Offset.zero, 0));
  late final Process _out;
  TestGesture? _touch;
  int frames = 0;

  /// How much of the clock has run that no frame has shown yet.
  int _clock = 0;

  double get seconds => frames / fps;

  Future<void> open(Widget child, String path, List<String> encode) async {
    tester.view
      ..devicePixelRatio = ratio
      ..physicalSize = size * ratio;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await Meltglass.precache();
      await Pour.precache();
      File(path).parent.createSync(recursive: true);
      _out = await Process.start('ffmpeg', [
        ...['-y', '-v', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgba'],
        ...['-s', '${(size.width * ratio).round()}x${(size.height * ratio).round()}'],
        ...['-r', '$fps', '-i', '-'],
        ...encode,
        path,
      ]);
      _out.stderr.listen(stderr.add);
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: Stack(
          textDirection: TextDirection.ltr,
          fit: StackFit.expand,
          children: [
            child,
            IgnorePointer(child: CustomPaint(painter: _Hand(_hand))),
          ],
        ),
      ),
    );
  }

  /// Lets time pass without filming it.
  Future<void> skip(int ms) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> _shoot() async {
    if (frames <= from || frames > to) return;
    final box = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = box.toImageSync(pixelRatio: ratio);
    await tester.runAsync(() async {
      final data = await image.toByteData();
      _out.stdin.add(data!.buffer.asUint8List());
      await _out.stdin.flush();
    });
    image.dispose();
  }

  /// Films [ms] of time. [each] is told how far it is, 0 to 1.
  Future<void> run(int ms, [Future<void> Function(double t)? each]) async {
    final count = (ms * fps / 1000).round();
    for (var i = 1; i <= count; i++) {
      await each?.call(i / count);
      if (_fade != 0) _show(_hand.value.$1, _hand.value.$2 + _fade);
      final to = (frames + 1) * 1000000 ~/ fps;
      await tester.pump(Duration(microseconds: to - _clock));
      _clock = to;
      frames++;
      await _shoot();
    }
  }

  double _fade = 0;
  void _show(Offset at, double shown) => _hand.value = (at, shown.clamp(0, 1));

  /// A finger comes down.
  Future<void> down(Offset at) async {
    _show(at, 0);
    _fade = 0.16;
    _touch = await tester.startGesture(at);
  }

  /// The finger moves to [to] in [ms].
  Future<void> move(Offset to, int ms, {Curve curve = Curves.easeInOutSine}) async {
    final from = _hand.value.$1;
    await run(ms, (t) async {
      final at = Offset.lerp(from, to, curve.transform(t))!;
      _show(at, _hand.value.$2);
      await _touch!.moveTo(at);
    });
  }

  Future<void> up() async {
    await _touch!.up();
    _fade = -0.1;
  }

  /// A short press.
  Future<void> tap(Offset at, {int held = 110}) async {
    await down(at);
    await run(held);
    await up();
  }

  Future<void> close() async {
    await tester.runAsync(() async {
      await _out.stdin.close();
      final code = await _out.exitCode;
      if (code != 0) throw StateError('ffmpeg: $code');
    });
  }
}

class _Hand extends CustomPainter {
  _Hand(this.at) : super(repaint: at);
  final ValueNotifier<(Offset, double)> at;

  @override
  void paint(Canvas canvas, Size size) {
    final (p, shown) = at.value;
    if (shown <= 0) return;
    final r = 15 + 6 * (1 - shown);
    canvas
      ..drawCircle(
        p,
        r + 1,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.28 * shown)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawCircle(p, r, Paint()..color = Colors.white.withValues(alpha: 0.5 * shown))
      ..drawCircle(
        p,
        r,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.95 * shown)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
  }

  @override
  bool shouldRepaint(_Hand old) => false;
}
