import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

// Left half red, right half blue.
ui.Image _halves() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 100, 200), Paint()..color = const Color(0xFFFF0000))
    ..drawRect(const Rect.fromLTWH(100, 0, 100, 200), Paint()..color = const Color(0xFF0000FF));
  return recorder.endRecording().toImageSync(200, 200);
}

void main() {
  testWidgets('glass bends the picture it is given', (tester) async {
    await tester.runAsync(Meltglass.precache);
    final picture = _halves();
    addTearDown(picture.dispose);
    final key = GlobalKey();

    Future<Color> seen(double bend, Offset at, {double mirror = 0}) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.square(
              dimension: 200,
              child: MeltSurface(
                tier: MeltTier.lite,
                frame: (size) => MeltFrame(
                  body: const Rect.fromLTWH(60, 60, 120, 80),
                  radius: 20,
                  backdrop: picture,
                  material: MeltMaterial(
                    tint: const Color(0x00FFFFFF),
                    solid: const Color(0xFFFFFFFF),
                    bend: bend,
                    bevel: 1,
                    split: 0,
                    rim: 0,
                    sheen: 0,
                    shade: 0,
                    mirror: mirror,
                    shadow: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final data = await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!;
      });
      final i = (at.dy.toInt() * 200 + at.dx.toInt()) * 4;
      return Color.fromARGB(
        data!.getUint8(i + 3),
        data.getUint8(i),
        data.getUint8(i + 1),
        data.getUint8(i + 2),
      );
    }

    const middle = Offset(90, 100);
    expect(await seen(0, middle), const Color(0xFFFF0000));
    // The same place as on the page, not stretched into the glass.
    expect(await seen(0, const Offset(110, 100)), const Color(0xFF0000FF));
    // At its left edge the glass looks inwards, past the border of the colours.
    expect(await seen(0, const Offset(62, 100)), const Color(0xFFFF0000));
    expect(await seen(90, const Offset(62, 100)), const Color(0xFF0000FF));
    // At its right edge, close to the blue, a rim that mirrors shows what is outside.
    final plain = await seen(150, const Offset(177, 100));
    final mirrored = await seen(150, const Offset(177, 100), mirror: 1);
    expect(plain.r, greaterThan(0.9));
    expect(mirrored.b, greaterThan(plain.b + 0.3));
    expect(tester.takeException(), isNull);
  });
}
