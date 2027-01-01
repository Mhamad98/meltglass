// Draws the pages of the showcase as pictures.
//
//   flutter test --enable-impeller tool/shots_test.dart
//   flutter test --enable-impeller tool/shots_test.dart --name hero
//
// The pictures land in build/shots.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';
import 'package:meltglass_example/app.dart';
import 'package:meltglass_example/art.dart';
import 'package:meltglass_example/hero.dart';
import 'package:meltglass_example/scenes/evening.dart';
import 'package:meltglass_example/scenes/showcase.dart';
import 'package:meltglass_example/scenes/ticket.dart';

const _sizes = {
  'phone': (Size(393, 852), 2.0, 1.0, EdgeInsets.only(top: 59, bottom: 34)),
  'small': (Size(360, 640), 2.0, 1.0, EdgeInsets.only(top: 24)),
  'big-text': (Size(393, 852), 2.0, 1.3, EdgeInsets.only(top: 59, bottom: 34)),
  'flat': (Size(852, 393), 2.0, 1.0, EdgeInsets.only(left: 59, right: 59, bottom: 21)),
  'tablet': (Size(820, 1180), 1.0, 1.0, EdgeInsets.only(top: 24, bottom: 20)),
  'desktop': (Size(1280, 800), 1.0, 1.0, EdgeInsets.zero),
};

Future<void> _font(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  final data = ByteData.sublistView(file.readAsBytesSync());
  await (FontLoader(family)..addFont(Future.value(data))).load();
}

final _key = GlobalKey();

Future<void> _open(WidgetTester tester, String size, {bool ku = false, Widget? home}) async {
  final (logical, ratio, text, safe) = _sizes[size]!;
  tester.view
    ..devicePixelRatio = ratio
    ..physicalSize = logical * ratio
    ..padding = FakeViewPadding(
      left: safe.left * ratio,
      top: safe.top * ratio,
      right: safe.right * ratio,
      bottom: safe.bottom * ratio,
    );
  tester.view.viewPadding = tester.view.padding;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: ShowcaseApp(kurdish: ku, home: home, fontFallback: const ['Arabic']),
    ),
  );
  await _run(tester, 1600);
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _shoot(WidgetTester tester, String name) async {
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = boundary.toImageSync(pixelRatio: tester.view.devicePixelRatio);
  await tester.runAsync(() async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
  image.dispose();
}

/// Pulls the slide on the page to its end.
Future<void> _slide(WidgetTester tester, [int steps = 20]) async {
  final box = tester.getRect(find.byType(MeltSlideToConfirm));
  final rtl =
      Directionality.of(tester.element(find.byType(MeltSlideToConfirm))) == TextDirection.rtl;
  final start = rtl
      ? box.centerRight - Offset(box.height / 2, 0)
      : box.centerLeft + Offset(box.height / 2, 0);
  final hand = await tester.startGesture(start);
  for (var i = 0; i < steps; i++) {
    await hand.moveBy(Offset((rtl ? -1 : 1) * box.width / 20, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  if (steps == 20) await hand.up();
}

void main() {
  setUpAll(() async {
    await _font('CupertinoSystemDisplay', '/System/Library/Fonts/SFNS.ttf');
    await _font('CupertinoSystemText', '/System/Library/Fonts/SFNS.ttf');
    await _font(
      'MaterialIcons',
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    await _font('Arabic', '/System/Library/Fonts/SFArabic.ttf');
    await _font('Menlo', '/System/Library/Fonts/SFNSMono.ttf');
  });

  void shot(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        await tester.runAsync(() async {
          await Meltglass.precache();
          await Pour.precache();
        });
        debugDisableShadows = false;
        try {
          await body(tester);
        } finally {
          debugDisableShadows = true;
        }
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  for (final size in _sizes.keys) {
    for (final ku in [false, true]) {
      final tail = '$size${ku ? '-ku' : ''}';
      shot('hero $tail', (tester) async {
        await _open(tester, size, ku: ku);
        await _shoot(tester, 'hero-$tail');
      });
      for (final (i, name) in ['ticket', 'evening', 'publish', 'home', 'maker'].indexed) {
        shot('$name $tail', (tester) async {
          await _open(
            tester,
            size,
            ku: ku,
            home: ShowcasePage(initial: i),
          );
          await _shoot(tester, '$name-$tail');
        });
      }
      shot('night $tail', (tester) async {
        await _open(tester, size, ku: ku, home: const ShowcasePage(initial: 1));
        tester.state<EveningSceneState>(find.byType(EveningScene)).turn();
        await _run(tester, 100);
        await _shoot(tester, 'night-$tail');
      });
      shot('bought $tail', (tester) async {
        await _open(tester, size, ku: ku, home: const ShowcasePage());
        tester.state<TicketSceneState>(find.byType(TicketScene)).turn(true);
        await _run(tester, 100);
        await _shoot(tester, 'bought-$tail');
      });
    }
  }

  // The moments between: a hand on the glass, a page half turned.
  shot('moments hero', (tester) async {
    await _open(tester, 'phone');
    final toy = tester.getRect(find.byType(GlassToy));
    final hand = await tester.startGesture(toy.topLeft + const Offset(312, 340));
    for (final (i, to) in const [Offset(-90, -30), Offset(-60, 30), Offset(-50, 20)].indexed) {
      for (var k = 0; k < 8; k++) {
        await hand.moveBy(to / 8);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _shoot(tester, 'moment-drag-$i');
    }
    await hand.up();
    await _run(tester, 160);
    await _shoot(tester, 'moment-drag-3');
  });
  shot('moments enter', (tester) async {
    await _open(tester, 'phone');
    await _slide(tester, 12);
    await _shoot(tester, 'moment-enter-0');
    await _slide(tester);
    for (var i = 1; i < 6; i++) {
      await _run(tester, 190);
      await _shoot(tester, 'moment-enter-$i');
    }
  });
  shot('moments night', (tester) async {
    await _open(tester, 'phone', home: const ShowcasePage(initial: 1));
    await tester.tap(find.byType(MeltActionButton));
    for (var i = 0; i < 6; i++) {
      await _run(tester, 170);
      await _shoot(tester, 'moment-night-$i');
    }
  });
  shot('moments share', (tester) async {
    await _open(tester, 'phone', home: const ShowcasePage(initial: 2));
    await tester.tap(find.byType(MeltSwitch));
    await _run(tester, 300);
    await tester.tap(find.byType(MeltActionButton));
    await _run(tester, 500);
    await _shoot(tester, 'moment-share-0');
    await _run(tester, 1800);
    await _shoot(tester, 'moment-share-1');
  });
  for (final ku in [false, true]) {
    shot('moments print $ku', (tester) async {
      await _open(tester, 'phone', ku: ku, home: const ShowcasePage(initial: 2));
      final group = find.byType(MeltButtonGroup);
      Offset at(double x) {
        final box = tester.getRect(group);
        return Offset(ku ? box.right - x : box.left + x, box.center.dy);
      }

      var n = 0;
      Future<void> take(int ms) async {
        await _run(tester, ms);
        await _shoot(tester, 'moment-print${ku ? '-ku' : ''}-${n++}');
      }

      final hand = await tester.startGesture(at(24));
      await take(250);
      await hand.moveTo(at(80));
      await take(200);
      await hand.moveTo(at(24));
      await hand.up();
      await take(700);
      await tester.tapAt(at(tester.getSize(group).width - 24));
      await take(180);
      await take(900);
    });
  }
  for (final ku in [false, true]) {
    shot('moments title $ku', (tester) async {
      await _open(tester, 'phone', ku: ku, home: const ShowcasePage(initial: 2));
      for (final label in ku ? ['زیاتر', 'وێنەیەکی تر'] : ['More', 'Another print']) {
        await tester.tap(find.bySemanticsLabel(label));
        if (label.length > 6) break;
        await _run(tester, 1200);
      }
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await _run(tester, 100);
        await _shoot(tester, 'moment-title${ku ? '-ku' : ''}-$i');
      }
    });
  }
  for (final ku in [false, true]) {
    final tail = ku ? '-ku' : '';
    shot('moments home $ku', (tester) async {
      await _open(tester, 'phone', ku: ku, home: const ShowcasePage(initial: 3));
      await tester.tap(find.byType(MeltSwitch));
      await _run(tester, 1200);
      await _shoot(tester, 'moment-home$tail-0');
      await tester.tap(find.byType(MeltSwitch));
      await _run(tester, 1200);
      await tester.tap(find.byType(MeltMenu));
      await _run(tester, 1200);
      await _shoot(tester, 'moment-home$tail-1');
      await tester.tapAt(const Offset(200, 120));
      await _run(tester, 1200);
      await tester.tap(find.byType(MeltBadge));
      await _run(tester, 1200);
      await _shoot(tester, 'moment-home$tail-2');
      await tester.tap(find.text(ku ? 'دایبخە' : 'Close it'));
      await _run(tester, 900);
      await _shoot(tester, 'moment-home$tail-3');
      final slider = tester.getRect(find.byType(MeltSlider));
      final hand = await tester.startGesture(slider.center);
      for (var i = 0; i < 20; i++) {
        await hand.moveBy(const Offset(4, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _shoot(tester, 'moment-home$tail-4');
      await hand.up();
      await _run(tester, 800);
      await tester.tap(find.byType(MeltSearch));
      await _run(tester, 1000);
      await tester.enterText(find.byType(EditableText), ku ? 'چێش' : 'kit');
      await _run(tester, 1200);
      await _shoot(tester, 'moment-home$tail-5');
    });
  }
  shot('moments group', (tester) async {
    await _open(tester, 'phone', home: const ShowcasePage(initial: 4));
    await tester.tap(find.text('Group'));
    await _run(tester, 800);
    await _shoot(tester, 'moment-group-0');
    await tester.tap(find.bySemanticsLabel('Cobalt'));
    await _run(tester, 800);
    final hand = await tester.startGesture(tester.getCenter(find.byType(MeltButtonGroup)));
    await _run(tester, 300);
    await _shoot(tester, 'moment-group-1');
    await hand.up();
  });
  shot('moments maker', (tester) async {
    await _open(tester, 'phone', home: const ShowcasePage(initial: 4));
    for (final (i, name) in ['Vermilion', 'Cobalt', 'Bottle green', 'Marigold'].indexed) {
      await tester.tap(find.bySemanticsLabel(name));
      await tester.tap(find.text(i.isEven ? 'Button' : 'Slide'));
      await _run(tester, 800);
      await _shoot(tester, 'moment-maker-$i');
    }
  });
}
