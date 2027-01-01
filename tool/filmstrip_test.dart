// Draws the motion of the controls as strips of frames, to look at it closely.
//
//   flutter test --enable-impeller tool/filmstrip_test.dart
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

Future<void> _load() async {
  final arabic = File('/System/Library/Fonts/SFArabic.ttf');
  if (arabic.existsSync()) {
    final bytes = ByteData.sublistView(arabic.readAsBytesSync());
    await (FontLoader('StripArabic')..addFont(Future.value(bytes))).load();
  }
  for (final path in ['/System/Library/Fonts/SFNS.ttf', '/System/Library/Fonts/Helvetica.ttc']) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    await (FontLoader(_font)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    return;
  }
}

class _Lines extends CustomPainter {
  const _Lines();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE6E8EC));
    final pen = Paint()..color = const Color(0x40000000);
    for (var x = 0.0; x < size.width; x += 22) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (var y = 0.0; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => false;
}

const _cell = Size(340, 92);

Widget _stage(Widget child, {TextDirection direction = TextDirection.ltr}) => MediaQuery(
  data: const MediaQueryData(devicePixelRatio: 2),
  child: Directionality(
    textDirection: direction,
    child: DefaultTextStyle(
      style: const TextStyle(
        fontFamily: _font,
        fontFamilyFallback: ['StripArabic'],
        color: Color(0xFF111111),
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: _cell,
          child: RepaintBoundary(
            key: const ValueKey('strip'),
            child: CustomPaint(
              painter: const _Lines(),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    ),
  ),
);

class _Strip {
  _Strip(this.tester);
  final WidgetTester tester;
  final List<ui.Image> frames = [];

  Future<void> shot() async {
    final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('strip')));
    frames.add(box.toImageSync(pixelRatio: 2));
  }

  /// [count] frames, [ms] apart.
  Future<void> run(int count, int ms) async {
    for (var i = 0; i < count; i++) {
      await shot();
      for (var t = 0; t < ms; t += 8) {
        await tester.pump(const Duration(milliseconds: 8));
      }
    }
  }

  Future<void> save(String name, {int columns = 4}) async {
    final w = _cell.width * 2;
    final h = _cell.height * 2;
    final rows = (frames.length / columns).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, f) in frames.indexed) {
      canvas.drawImage(f, Offset((i % columns) * (w + 6), (i ~/ columns) * (h + 6)), Paint());
    }
    final picture = recorder.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage((columns * (w + 6)).toInt(), (rows * (h + 6)).toInt());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/filmstrips/$name.png')..createSync(recursive: true);
      file.writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

/// A group whose items can be changed from outside.
class _Photo extends StatefulWidget {
  const _Photo({super.key, this.axis = Axis.horizontal});
  final Axis axis;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  bool together = false, more = false, liked = false;

  void set(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => MeltButtonGroup(
    axis: widget.axis,
    together: together,
    haptics: false,
    items: [
      MeltGroupItem(
        id: 'like',
        label: 'Liked',
        icon: const Icon(Icons.favorite),
        showLabel: liked,
        color: liked ? const Color(0xFFE5283A) : null,
        onPressed: () => set(() => liked = !liked),
      ),
      if (more)
        MeltGroupItem(id: 'edit', label: 'Edit', icon: const Icon(Icons.edit), onPressed: () {}),
      MeltGroupItem(id: 'save', label: 'Save', icon: const Icon(Icons.bookmark), onPressed: () {}),
      MeltGroupItem(
        id: 'send',
        label: 'Send',
        showLabel: widget.axis == Axis.horizontal,
        icon: widget.axis == Axis.horizontal ? null : const Icon(Icons.send),
        color: const Color(0xFF0A6CFF),
        onPressed: () {},
      ),
    ],
  );
}

void main() {
  setUpAll(() async {
    await _load();
    final root = Platform.environment['FLUTTER_ROOT'];
    final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  });

  Future<void> ready(WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1200, 800);
    await tester.runAsync(Meltglass.precache);
  }

  testWidgets('action button', (tester) async {
    await ready(tester);
    await tester.pumpWidget(
      _stage(
        MeltActionButton(
          label: 'Deploy now',
          pendingLabel: 'Deploying',
          successLabel: 'Deployed',
          color: const Color(0xFF0A6CFF),
          successColor: const Color(0xFF1FA855),
          haptics: false,
          onAction: () => Future<void>.delayed(const Duration(milliseconds: 700)),
        ),
      ),
    );
    await tester.pump();
    final strip = _Strip(tester);
    final touch = await tester.startGesture(tester.getCenter(find.byType(MeltActionButton)));
    await strip.run(4, 48);
    await touch.up();
    await strip.run(12, 48);
    await strip.run(8, 64);
    tester.state<MeltActionButtonState>(find.byType(MeltActionButton)).reset();
    await strip.run(12, 48);
    await strip.save('action_button');
  });

  for (final (name, color, grip) in [
    ('body', const Color(0xFF0A6CFF), const Offset(50, 30)),
    ('droplet', null, const Offset(-20, 24)),
  ]) {
    testWidgets('touch $name', (tester) async {
      await ready(tester);
      await tester.pumpWidget(
        _stage(
          MeltActionButton(label: 'Deploy now', color: color, haptics: false, onAction: () {}),
        ),
      );
      await tester.pump();
      final strip = _Strip(tester);
      final box = tester.getRect(find.byType(MeltActionButton));
      final touch = await tester.startGesture(
        Offset(grip.dx < 0 ? box.right + grip.dx : box.left + grip.dx, box.top + grip.dy),
      );
      await strip.run(4, 56);
      for (final by in const [Offset(30, 0), Offset(40, 0), Offset(-60, 30), Offset(-100, 10)]) {
        await touch.moveBy(by);
        await strip.run(3, 72);
      }
      // By now too far from the body to count, but still on the droplet's button.
      await touch.up();
      await strip.run(12, 40);
      await strip.save('touch_$name');
    });
  }

  for (final direction in TextDirection.values) {
    testWidgets('group ${direction.name}', (tester) async {
      await ready(tester);
      final key = GlobalKey<_PhotoState>();
      await tester.pumpWidget(_stage(_Photo(key: key), direction: direction));
      await tester.pump();
      final strip = _Strip(tester);
      final rtl = direction == TextDirection.rtl;
      final box = tester.getRect(find.byType(MeltButtonGroup));
      double x(double from) => rtl ? box.right - from : box.left + from;
      // Held, slid along to the last one, let go.
      final touch = await tester.startGesture(Offset(x(24), box.center.dy));
      await strip.run(4, 48);
      for (var i = 0; i < 8; i++) {
        await touch.moveTo(Offset(x(24 + 16.0 * (i + 1)), box.center.dy));
        await strip.run(1, 32);
      }
      await touch.up();
      await strip.run(4, 64);
      key.currentState!.set(() => key.currentState!.liked = true);
      await strip.run(4, 64);
      key.currentState!.set(() => key.currentState!.more = true);
      await strip.run(8, 64);
      key.currentState!.set(() => key.currentState!.together = true);
      await strip.run(8, 48);
      final held = await tester.startGesture(box.center);
      await held.moveBy(const Offset(0, 40));
      await strip.run(4, 64);
      await held.up();
      key.currentState!.set(() => key.currentState!.together = false);
      await strip.run(8, 64);
      key.currentState!.set(() => key.currentState!.more = false);
      await strip.run(8, 48);
      await strip.save('group_${direction.name}');
    });
  }

  for (final (name, direction, texts) in [
    (
      'latin',
      TextDirection.ltr,
      ['Deploy now', 'Deploying', 'Deployed', 'All done', '18:42', '18:43'],
    ),
    (
      'kurdish',
      TextDirection.rtl,
      ['ڕایبکێشە بۆ کڕین', 'ڕایبکێشە بۆ ناردن', 'کەمێک چاوەڕێ بە', 'کڕدرا'],
    ),
  ]) {
    testWidgets('text $name', (tester) async {
      await ready(tester);
      Widget page(String text) => _stage(
        MeltText(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
        ),
        direction: direction,
      );
      await tester.pumpWidget(page(texts.first));
      final strip = _Strip(tester);
      for (final text in texts.skip(1)) {
        await tester.pumpWidget(page(text));
        await strip.run(16, 32);
      }
      await strip.save('text_$name');
    });
  }

  testWidgets('group stacked', (tester) async {
    await ready(tester);
    final key = GlobalKey<_PhotoState>();
    await tester.pumpWidget(
      _stage(
        SizedBox(
          height: 88,
          child: FittedBox(
            child: _Photo(key: key, axis: Axis.vertical),
          ),
        ),
      ),
    );
    await tester.pump();
    final strip = _Strip(tester);
    final touch = await tester.startGesture(tester.getCenter(find.byType(MeltButtonGroup)));
    await strip.run(4, 64);
    await touch.moveBy(const Offset(0, 26));
    await strip.run(4, 64);
    await touch.up();
    key.currentState!.set(() => key.currentState!.together = true);
    await strip.run(8, 64);
    key.currentState!.set(() => key.currentState!.together = false);
    await strip.run(8, 64);
    await strip.save('group_stacked');
  });

  testWidgets('slide to confirm', (tester) async {
    await ready(tester);
    await tester.pumpWidget(
      _stage(
        SizedBox(
          width: 300,
          child: MeltSlideToConfirm(
            label: 'Slide to send',
            pendingLabel: 'Sending',
            successLabel: 'Sent',
            hint: false,
            haptics: false,
            onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 700)),
          ),
        ),
      ),
    );
    await tester.pump();
    final strip = _Strip(tester);
    final from = tester.getTopLeft(find.byType(MeltSlideToConfirm)) + const Offset(28, 28);
    final touch = await tester.startGesture(from);
    for (var i = 0; i < 12; i++) {
      await touch.moveBy(Offset(i < 2 ? 12 : 16, 0));
      await strip.run(1, 32);
    }
    await strip.run(2, 120);
    await touch.moveBy(const Offset(80, 0));
    await strip.run(10, 56);
    await strip.run(6, 80);
    tester.state<MeltSlideToConfirmState>(find.byType(MeltSlideToConfirm)).reset();
    await strip.run(10, 56);
    await touch.up();
    await strip.save('slide_to_confirm');
  });
}
