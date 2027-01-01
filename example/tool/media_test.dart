// Films the controls for the README.
//
//   flutter test --enable-impeller tool/media_test.dart
//
// The films land in build/media. Needs ffmpeg.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';
import 'package:meltglass_example/app.dart';
import 'package:meltglass_example/art.dart';
import 'package:meltglass_example/hero.dart';
import 'package:meltglass_example/look.dart';
import 'package:meltglass_example/strings.dart';
import 'package:meltglass_example/wordmark.dart';

import 'film.dart';

const _card = Size(400, 220);

const _mp4 = [
  ...['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '10', '-pix_fmt', 'yuv420p'],
];

Widget _app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(brightness: Brightness.dark, fontFamilyFallback: const ['Arabic']),
  builder: (context, child) => Words(
    kurdish: false,
    onSwitch: () {},
    child: MeltTheme(
      brightness: Brightness.dark,
      child: MeltStage(child: child!),
    ),
  ),
  home: child,
);

/// A control on a piece of art.
Widget _on(Pour pour, Widget child) => Scaffold(
  body: Stack(
    fit: StackFit.expand,
    children: [
      Baked(id: pour, paint: pour.paint),
      Center(child: child),
    ],
  ),
);

class _Photo extends StatefulWidget {
  const _Photo();
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  bool liked = false, more = false;

  @override
  Widget build(BuildContext context) => MeltButtonGroup(
    size: MeltSize.lg,
    items: [
      MeltGroupItem(
        id: 'like',
        label: liked ? 'Liked' : 'Like',
        showLabel: liked,
        icon: Icon(liked ? Icons.favorite : Icons.favorite_border),
        color: liked ? const Color(0xFFFF2D55) : null,
        onPressed: () => setState(() => liked = !liked),
      ),
      if (more)
        MeltGroupItem(id: 'edit', label: 'Edit', icon: const Icon(Icons.tune), onPressed: () {}),
      MeltGroupItem(
        id: 'save',
        label: 'Save',
        icon: const Icon(Icons.bookmark_border),
        onPressed: () {},
      ),
      MeltGroupItem(
        id: 'more',
        label: 'More',
        icon: Icon(more ? Icons.close : Icons.add),
        onPressed: () => setState(() => more = !more),
      ),
    ],
  );
}

void main() {
  setUpAll(loadFonts);

  void film(String name, Future<void> Function(WidgetTester) body) => testWidgets(
    name,
    (tester) async {
      debugDisableShadows = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    timeout: Timeout.none,
  );

  film('banner', (tester) async {
    const size = Size(800, 400);
    const pour = Pour(Batch.furnace, seed: 6, canes: 9, twist: 1.2, angle: 0.18);
    final letters = Rect.fromCenter(
      center: size.center(const Offset(0, 6)),
      width: 470,
      height: 470 / Wordmark.aspect,
    );
    final film = Film(tester, size, 2);
    final picture = ValueNotifier<Never?>(null);
    await film.open(
      _app(
        Stack(
          fit: StackFit.expand,
          children: [
            Baked(
              id: 'banner',
              paint: (canvas, size) {
                pour.paint(canvas, size);
                Wordmark.paintGlass(
                  canvas,
                  letters,
                  color: cream,
                  shade: const Color(0xFFFF9E86),
                  shadow: const Color(0xFF3A0510),
                );
              },
            ),
            GlassToy(letters: letters, floor: size.height - 10, on: picture),
          ],
        ),
      ),
      'build/media/meltglass.mp4',
      _mp4,
    );
    await film.skip(1500);
    final toy = tester.state<GlassToyState>(find.byType(GlassToy));
    final home = toy.places;
    await film.run(300);
    await film.down(home[0]);
    await film.run(120);
    await film.move(home[1] + const Offset(-60, -40), 900);
    await film.move(home[3] + const Offset(60, 60), 900);
    await film.move(home[2] + const Offset(40, -60), 800);
    await film.move(home[0], 1000);
    await film.up();
    await film.run(700);
    await film.close();
  });

  film('sweep', (tester) async {
    const size = Size(393, 852);
    tester.view.padding = const FakeViewPadding(top: 118, bottom: 68);
    final film = Film(tester, size, 2);
    await film.open(const ShowcaseApp(fontFallback: ['Arabic']), 'build/media/sweep.mp4', _mp4);
    await film.skip(1600);
    final box = tester.getRect(find.byType(MeltSlideToConfirm));
    await film.run(300);
    await film.down(box.centerLeft + const Offset(32, 0));
    await film.run(160);
    await film.move(box.centerRight - const Offset(28, 0), 900);
    await film.up();
    await film.run(3200);
    await film.close();
  });

  film('slide', (tester) async {
    final film = Film(tester, _card, 2);
    await film.open(
      _app(
        _on(
          Pour(
            Batch.lagoon,
            seed: 3,
            canes: 6,
            twist: 1.1,
            angle: 0.2,
            sheets: [Sheet(0.25, -0.24, Batch.lagoon.deep)],
          ),
          SizedBox(
            width: 320,
            child: MeltSlideToConfirm(
              label: 'Slide to pay',
              pendingLabel: 'Paying',
              successLabel: 'Paid',
              size: MeltSize.xl,
              color: const Color(0xFF1238E6),
              trackColor: const Color(0xFFC9F23B),
              hint: false,
              haptics: false,
              resetAfter: const Duration(milliseconds: 1100),
              onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 900)),
            ),
          ),
        ),
      ),
      'build/media/slide.mp4',
      _mp4,
    );
    await film.skip(600);
    final box = tester.getRect(find.byType(MeltSlideToConfirm));
    await film.run(400);
    await film.down(box.centerLeft + const Offset(36, 0));
    await film.run(160);
    await film.move(box.centerRight - const Offset(30, 0), 1100);
    await film.up();
    await film.run(3300);
    await film.close();
  });

  film('button', (tester) async {
    final film = Film(tester, _card, 2);
    await film.open(
      _app(
        _on(
          const Pour(Batch.sea, seed: 11, canes: 6, twist: 1, angle: 0.3),
          MeltActionButton(
            label: 'Deploy',
            pendingLabel: 'Deploying',
            successLabel: 'Deployed',
            size: MeltSize.xl,
            color: const Color(0xFFFF6B57),
            foreground: Batch.sea.deep,
            successColor: const Color(0xFF0B6B4F),
            haptics: false,
            resetAfter: const Duration(milliseconds: 1000),
            onAction: () => Future<void>.delayed(const Duration(milliseconds: 1100)),
          ),
        ),
      ),
      'build/media/button.mp4',
      _mp4,
    );
    await film.skip(600);
    await film.run(400);
    await film.tap(tester.getCenter(find.text('Deploy')), held: 260);
    await film.run(3900);
    await film.close();
  });

  film('group', (tester) async {
    final film = Film(tester, _card, 2);
    await film.open(
      _app(
        _on(const Pour(Batch.furnace, seed: 17, canes: 6, twist: 1.3, angle: 0.1), const _Photo()),
      ),
      'build/media/group.mp4',
      _mp4,
    );
    await film.skip(600);
    Offset on(String label) => tester.getCenter(find.bySemanticsLabel(label));
    await film.run(300);
    await film.down(on('Save'));
    await film.run(200);
    await film.move(on('Like'), 450);
    await film.run(120);
    await film.up();
    await film.run(700);
    await film.tap(on('More'), held: 140);
    await film.run(1000);
    await film.tap(on('More'), held: 140);
    await film.run(700);
    await film.tap(on('Liked'), held: 140);
    await film.run(800);
    await film.close();
  });

  film('text', (tester) async {
    final film = Film(tester, _card, 2);
    final text = ValueNotifier('Liquid');
    await film.open(
      _app(
        _on(
          Pour(
            Batch.lagoon,
            seed: 8,
            canes: 5,
            twist: 1,
            angle: 0.1,
            sheets: [Sheet(0.25, -0.5, Batch.lagoon.deep)],
          ),
          ValueListenableBuilder(
            valueListenable: text,
            builder: (context, value, _) => MeltText(
              value,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 62, fontWeight: FontWeight.w800, color: cream),
            ),
          ),
        ),
      ),
      'build/media/text.mp4',
      _mp4,
    );
    await film.skip(600);
    for (final next in ['Light', 'Night', 'بەیانی باش', 'شەو باش', 'Liquid']) {
      await film.run(next == 'Light' ? 500 : 950);
      text.value = next;
    }
    await film.run(700);
    await film.close();
  });
}
