// Draws the motion of the smaller controls as strips of frames.
//
//   flutter test --enable-impeller tool/parts_filmstrip_test.dart
//
// The pictures land in build/filmstrips.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

Future<void> _font(String family, String path) async {
  final bytes = ByteData.sublistView(File(path).readAsBytesSync());
  await (FontLoader(family)..addFont(Future.value(bytes))).load();
}

class _Bands extends CustomPainter {
  const _Bands();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFF14204A), BlendMode.src);
    const colors = [Color(0xFFFF4B2B), Color(0xFFFFB300), Color(0xFF17C3B2), Color(0xFFFF5FA2)];
    for (var i = 0; i < 9; i++) {
      final x = i * 74.0 - 120;
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x + 34, 0)
          ..lineTo(x + 34 + size.height * 0.5, size.height)
          ..lineTo(x + size.height * 0.5, size.height)
          ..close(),
        Paint()..color = colors[i % 4],
      );
    }
  }

  @override
  bool shouldRepaint(_Bands old) => false;
}

class _Strip {
  _Strip(this.tester, this.size);

  final WidgetTester tester;
  final Size size;
  final List<ui.Image> frames = [];

  Future<void> show(Widget child, {bool rtl = false, bool light = false}) async {
    tester.view
      ..devicePixelRatio = 1.5
      ..physicalSize = size * 1.5;
    addTearDown(tester.view.reset);
    await tester.runAsync(Meltglass.precache);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('strip'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Strip', fontFamilyFallback: const ['StripArabic']),
          builder: (context, child) => Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: MeltTheme(brightness: light ? Brightness.light : Brightness.dark, child: child!),
          ),
          home: Scaffold(
            body: CustomPaint(
              painter: const _Bands(),
              child: SizedBox.expand(child: child),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> run(int count, int ms) async {
    for (var i = 0; i < count; i++) {
      final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('strip')));
      frames.add(box.toImageSync(pixelRatio: 1.5));
      for (var t = 0; t < ms; t += 8) {
        await tester.pump(const Duration(milliseconds: 8));
      }
    }
  }

  Future<void> save(String name, {int columns = 6}) async {
    final w = size.width * 1.5 + 4;
    final h = size.height * 1.5 + 4;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, f) in frames.indexed) {
      canvas.drawImage(f, Offset((i % columns) * w, (i ~/ columns) * h), Paint());
    }
    final picture = recorder.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(
        (columns * w).toInt(),
        ((frames.length / columns).ceil() * h).toInt(),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/filmstrips/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

/// Rebuilds what is around a value.
class _Held<T> extends StatefulWidget {
  const _Held(this.first, this.builder, {super.key});

  final T first;
  final Widget Function(T value, ValueChanged<T> set) builder;

  @override
  State<_Held<T>> createState() => _HeldState<T>();
}

class _HeldState<T> extends State<_Held<T>> {
  late T value = widget.first;

  void set(T v) => setState(() => value = v);

  @override
  Widget build(BuildContext context) => widget.builder(value, set);
}

void main() {
  setUpAll(() async {
    await _font('Strip', '/System/Library/Fonts/SFNS.ttf');
    await _font('StripArabic', '/System/Library/Fonts/SFArabic.ttf');
    final root = Platform.environment['FLUTTER_ROOT'];
    await _font(
      'MaterialIcons',
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  });

  testWidgets('switch', (tester) async {
    final s = _Strip(tester, const Size(150, 80));
    await s.show(
      Center(
        child: _Held(false, (v, set) => MeltSwitch(value: v, onChanged: set, size: MeltSize.lg)),
      ),
    );
    await tester.tap(find.byType(MeltSwitch));
    await s.run(12, 32);
    final finger = await tester.startGesture(tester.getCenter(find.byType(MeltSwitch)));
    await tester.pump(const Duration(milliseconds: 150));
    await s.run(2, 48);
    await finger.moveBy(const Offset(-20, 0));
    await s.run(2, 48);
    await finger.moveBy(const Offset(-20, 0));
    await s.run(2, 64);
    await finger.up();
    await s.run(6, 40);
    await s.save('switch', columns: 12);
  });

  testWidgets('slider', (tester) async {
    final s = _Strip(tester, const Size(300, 130));
    await s.show(
      Align(
        alignment: const Alignment(0, 0.6),
        child: SizedBox(
          width: 260,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Held(0.2, (v, set) => MeltSlider(value: v, onChanged: set)),
              _Held(
                0.5,
                (v, set) => MeltSlider(
                  value: v,
                  onChanged: set,
                  divisions: 4,
                  size: MeltSize.sm,
                  showValue: false,
                  color: const Color(0xFFFF5FA2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final box = tester.getRect(find.byType(MeltSlider).first);
    final finger = await tester.startGesture(box.centerLeft + const Offset(62, 0));
    await s.run(5, 40);
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(14, 0));
      await s.run(1, 32);
    }
    await s.run(3, 60);
    await finger.up();
    await s.run(6, 48);
    await s.save('slider');
  });

  testWidgets('badge', (tester) async {
    final s = _Strip(tester, const Size(90, 80));
    await s.show(
      Center(
        child: _Held(
          0,
          (v, set) => GestureDetector(
            onTap: () => set(v == 0 ? 3 : (v == 3 ? 128 : 0)),
            child: MeltBadge(
              count: v,
              child: const Icon(Icons.mail, size: 44, color: Colors.white),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(MeltBadge));
      await tester.pump();
      await s.run(12, 32);
    }
    await s.save('badge', columns: 12);
  });

  for (final rtl in [false, true]) {
    testWidgets('menu ${rtl ? 'rtl' : 'ltr'}', (tester) async {
      final s = _Strip(tester, const Size(290, 330));
      await s.show(
        rtl: rtl,
        light: rtl,
        Align(
          alignment: const Alignment(0.5, -0.9),
          child: MeltMenu(
            items: [
              MeltMenuItem(
                label: rtl ? 'ناوی بگۆڕە' : 'Rename',
                icon: const Icon(Icons.edit),
                onPressed: () {},
              ),
              MeltMenuItem(
                label: rtl ? 'بینێرە' : 'Share',
                icon: const Icon(Icons.ios_share),
                onPressed: () {},
              ),
              MeltMenuItem(
                label: rtl ? 'شاردنەوە' : 'Hide',
                icon: const Icon(Icons.visibility_off),
                onPressed: null,
              ),
              MeltMenuItem(
                label: rtl ? 'بیسڕەوە' : 'Delete',
                icon: const Icon(Icons.delete),
                destructive: true,
                startsGroup: true,
                onPressed: () {},
              ),
            ],
            builder: (context, menu) => MeltButtonGroup(
              items: [
                MeltGroupItem(
                  label: 'More',
                  icon: const Icon(Icons.more_horiz),
                  onPressed: menu.toggle,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byType(MeltButtonGroup));
      await tester.pump();
      await s.run(12, 32);
      await tester.pumpAndSettle();
      final finger = await tester.startGesture(
        tester.getCenter(find.text(rtl ? 'ناوی بگۆڕە' : 'Rename')),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await s.run(2, 64);
      await finger.moveTo(tester.getCenter(find.text(rtl ? 'بیسڕەوە' : 'Delete')));
      await s.run(4, 32);
      await finger.up();
      await tester.pump();
      await s.run(6, 40);
      await s.save('menu_${rtl ? 'rtl' : 'ltr'}', columns: 8);
    });
  }

  for (final rtl in [false, true]) {
    testWidgets('search ${rtl ? 'rtl' : 'ltr'}', (tester) async {
      final s = _Strip(tester, const Size(320, 80));
      await s.show(
        rtl: rtl,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: MeltSearch(
              label: rtl ? 'گەڕان' : 'Search',
              placeholder: rtl ? 'بۆ چی دەگەڕێیت؟' : 'Songs and people',
              haptics: false,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(MeltSearch));
      await tester.pump();
      await s.run(8, 40);
      await tester.enterText(find.byType(EditableText), rtl ? 'گۆرانی' : 'night');
      await tester.pump();
      await s.run(8, 40);
      final box = tester.getRect(find.byType(MeltSearch));
      await tester.tapAt(
        rtl ? box.centerLeft + const Offset(20, 0) : box.centerRight - const Offset(20, 0),
      );
      await tester.pump();
      await s.run(4, 48);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await s.run(8, 40);
      await s.save('search_${rtl ? 'rtl' : 'ltr'}', columns: 4);
    });
  }

  testWidgets('toast', (tester) async {
    final s = _Strip(tester, const Size(340, 220));
    await s.show(const SizedBox());
    final context = tester.element(find.byType(Scaffold));
    final one = MeltToast.show(
      context,
      'Uploading',
      icon: const Icon(Icons.cloud_upload),
      duration: null,
    );
    await tester.pump();
    await s.run(10, 32);
    await tester.pumpAndSettle();
    MeltToast.show(
      context,
      'Link copied',
      color: const Color(0xFF1FB866),
      action: MeltToastAction('Undo', () {}),
    );
    await tester.pump();
    await s.run(10, 32);
    one.update('Uploaded, and everyone can see it');
    await tester.pump();
    await s.run(5, 64);
    one.close();
    await tester.pump();
    await s.run(5, 48);
    await tester.pump(const Duration(seconds: 4));
    await s.run(5, 48);
    await tester.pumpAndSettle();
    await s.save('toast', columns: 5);
  });
}
