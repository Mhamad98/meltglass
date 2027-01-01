// Draws a page turning behind the wave as strips of frames.
//
//   flutter test --enable-impeller tool/stage_filmstrip_test.dart
//
// The pictures land in build/filmstrips.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

const _font = 'Strip';
const _phone = Size(393, 760);

Future<void> _loadFont() async {
  final file = File('/System/Library/Fonts/SFNS.ttf');
  if (!file.existsSync()) return;
  await (FontLoader(
    _font,
  )..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())))).load();
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.dark, required this.accent, this.control});
  final String title;
  final bool dark;
  final Color accent;
  final Widget? control;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF111214);
    return MeltTheme(
      brightness: dark ? Brightness.dark : Brightness.light,
      child: Material(
        color: dark ? const Color(0xFF0C0D10) : const Color(0xFFF6F7F9),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              Text(
                title,
                style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1, color: ink),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Liquid glass controls that melt and stretch',
                    style: TextStyle(fontSize: 15, color: ink.withValues(alpha: 0.6)),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                spacing: 12,
                children: [
                  for (final a in [1.0, 0.55, 0.25])
                    Expanded(
                      child: Container(
                        height: 90,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: a),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              ?control,
              const SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );
  }
}

void main() {
  setUpAll(_loadFont);

  Future<void> film(
    WidgetTester tester,
    String name, {
    required bool dark,
    MeltSweepFrom from = MeltSweepFrom.control,
  }) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = _phone * 2;
    await tester.runAsync(Meltglass.precache);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('strip'),
        child: MaterialApp(
          navigatorKey: nav,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: _font),
          builder: (context, child) => MeltStage(child: child!),
          home: _Page(
            title: 'Glass that bends.',
            dark: false,
            accent: const Color(0xFFFF9500),
            control: MeltSlideToConfirm(
              label: 'Slide to explore',
              pendingLabel: 'Opening',
              successLabel: 'Ready',
              hint: false,
              haptics: false,
              sweep: MeltSweep(
                from: from,
                change: () => nav.currentState!.pushReplacement(
                  MeltSweep.route<void>(
                    (_) =>
                        _Page(title: 'The next page', dark: dark, accent: const Color(0xFF34C759)),
                  ),
                ),
              ),
              onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 500)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final frames = <ui.Image>[];
    Future<void> run(int count, int ms) async {
      for (var i = 0; i < count; i++) {
        final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('strip')));
        frames.add(box.toImageSync(pixelRatio: 1.4));
        for (var t = 0; t < ms; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
    }

    final touch = await tester.startGesture(
      tester.getTopLeft(find.byType(MeltSlideToConfirm)) + const Offset(28, 28),
    );
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 6; j++) {
        await touch.moveBy(const Offset(15, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await run(1, 16);
    }
    await touch.moveBy(const Offset(80, 0));
    await run(1, 400);
    await run(1, 420);
    await run(1, 220); // the strike
    await run(2, 96);
    await touch.up();
    await run(11, 96);
    await run(5, 224);

    const columns = 8;
    final w = frames.first.width;
    final h = frames.first.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, f) in frames.indexed) {
      canvas.drawImage(f, Offset((i % columns) * (w + 10.0), (i ~/ columns) * (h + 10.0)), Paint());
    }
    final picture = recorder.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(
        columns * (w + 10),
        (frames.length / columns).ceil() * (h + 10),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/filmstrips/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
    expect(find.text('The next page'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  testWidgets('light to light', (t) => film(t, 'stage_light', dark: false));
  testWidgets('light to dark', (t) => film(t, 'stage_dark', dark: true));
  testWidgets('from the top', (t) => film(t, 'stage_top', dark: false, from: MeltSweepFrom.top));
}
