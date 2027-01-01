import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';
import 'package:meltglass_example/app.dart';
import 'package:meltglass_example/hero.dart';
import 'package:meltglass_example/scenes/maker.dart';
import 'package:meltglass_example/scenes/showcase.dart';
import 'package:meltglass_example/scenes/ticket_object.dart';

/// Real fonts, since the one tests use makes every letter a square.
Future<bool> _font(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return false;
  final data = ByteData.sublistView(file.readAsBytesSync());
  await (FontLoader(family)..addFont(Future.value(data))).load();
  return true;
}

const _phone = Size(393, 852);

Future<void> _open(
  WidgetTester tester, {
  Size size = _phone,
  bool ku = false,
  int? scene,
  double text = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // The art's shader is left out: a pour is then a plain gradient, and quick.
  await tester.runAsync(Meltglass.precache);
  await tester.pumpWidget(
    ShowcaseApp(
      kurdish: ku,
      home: scene == null ? null : ShowcasePage(initial: scene),
    ),
  );
  await _run(tester, 2000);
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _slide(WidgetTester tester) async {
  final slide = find.byType(MeltSlideToConfirm);
  final box = tester.getRect(slide);
  final rtl = Directionality.of(tester.element(slide)) == TextDirection.rtl;
  final start = rtl
      ? box.centerRight - Offset(box.height / 2, 0)
      : box.centerLeft + Offset(box.height / 2, 0);
  await tester.timedDragFrom(
    start,
    Offset(rtl ? -box.width : box.width, 0),
    const Duration(milliseconds: 300),
  );
}

void main() {
  var arabic = false;
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    await _font('Roboto', '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
    arabic = await _font('Arabic', '/System/Library/Fonts/SFArabic.ttf');
  });

  for (final ku in [false, true]) {
    testWidgets('slides from the hero into the showcase, ${ku ? 'Kurdish' : 'English'}', (
      tester,
    ) async {
      await _open(tester, ku: ku);
      expect(find.byType(GlassToy), findsOneWidget);
      await _slide(tester);
      await _run(tester, 4000);
      expect(find.byType(ShowcasePage), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(ku ? 'گەڕانەوە بۆ سەرەتا' : 'Back to the start'));
      await _run(tester, 2000);
      expect(find.byType(GlassToy), findsOneWidget);
    });
  }

  testWidgets('switches the language', (tester) async {
    await _open(tester);
    await tester.tap(find.text('کوردی'));
    await _run(tester, 600);
    expect(find.text('English'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(GlassToy))), TextDirection.rtl);
  });

  for (final (name, size, text) in const [
    ('phone', _phone, 1.0),
    ('phone with large text', _phone, 1.3),
    ('small phone', Size(360, 640), 1.0),
    ('small phone with large text', Size(360, 640), 1.3),
    ('phone on its side', Size(852, 393), 1.0),
    ('phone on its side with large text', Size(852, 393), 1.3),
    ('tablet', Size(820, 1180), 1.0),
    ('desktop', Size(1280, 800), 1.0),
  ]) {
    testWidgets('fits a $name', (tester) async {
      for (final ku in [false, if (arabic) true]) {
        await _open(tester, size: size, ku: ku, text: text);
        for (var scene = 0; scene < 5; scene++) {
          await tester.pumpWidget(const SizedBox());
          await _open(tester, size: size, ku: ku, text: text, scene: scene);
          // An overflow is thrown as an exception.
          expect(tester.takeException(), isNull, reason: 'scene $scene, kurdish: $ku');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('sells a ticket and goes back', (tester) async {
    await _open(tester, scene: 0);
    expect(find.byType(TicketObject), findsNothing);
    await _slide(tester);
    await _run(tester, 5000);
    expect(find.byType(TicketObject), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Back to the poster'));
    await _run(tester, 500);
    expect(find.byType(TicketObject), findsNothing);
  });

  testWidgets('turns evening to night and back', (tester) async {
    await _open(tester, scene: 1);
    expect(find.text('18:42'), findsOneWidget);
    await tester.tap(find.text('Good night'));
    await _run(tester, 4000);
    expect(find.text('22:10'), findsOneWidget);
    await tester.tap(find.text('Good morning'));
    await _run(tester, 4000);
    expect(find.text('18:42'), findsOneWidget);
  });

  testWidgets('fails to share without a network, then shares', (tester) async {
    await _open(tester, scene: 2);
    await tester.tap(find.byType(MeltSwitch));
    await _run(tester, 300);
    await tester.tap(find.text('Share'));
    await _run(tester, 2000);
    expect(find.text('No network. Try again'), findsOneWidget);
    await tester.tap(find.byType(MeltSwitch));
    await _run(tester, 300);
    await tester.tap(find.text('No network. Try again'));
    await _run(tester, 2000);
    expect(find.text('Shared'), findsOneWidget);
    await _run(tester, 4000);
    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('the print can be liked, changed and turned', (tester) async {
    await _open(tester, scene: 2);
    final group = find.byType(MeltButtonGroup);
    Future<void> press(String label) async {
      await tester.tap(find.descendant(of: group, matching: find.bySemanticsLabel(label)));
      await _run(tester, 1500);
      expect(tester.takeException(), isNull);
    }

    List<String> labels() => [
      for (final item in tester.widget<MeltButtonGroup>(group).items) item.label,
    ];
    await press('Like');
    await press('More');
    expect(labels(), ['Liked', 'Save', 'Another print', 'Turn it', 'Less']);
    expect(find.text('Low tide'), findsOneWidget);
    await press('Another print');
    expect(find.text('Low light'), findsOneWidget);
    await press('Turn it');
    await press('Less');
    await press('Liked');
    expect(labels(), ['Like', 'Save', 'More']);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('everything still fits with all the buttons out', (tester) async {
    for (final size in const [Size(360, 640), Size(852, 393)]) {
      for (final ku in [false, if (arabic) true]) {
        await tester.pumpWidget(const SizedBox());
        await _open(tester, size: size, ku: ku, scene: 2, text: 1.3);
        final group = find.byType(MeltButtonGroup);
        final labels = ku ? ['لایکی بکە', 'زیاتر'] : ['Like', 'More'];
        for (final label in labels) {
          await tester.tap(find.bySemanticsLabel(label));
          await _run(tester, 1500);
        }
        expect(tester.takeException(), isNull);
        expect(tester.getRect(group).left, greaterThanOrEqualTo(0));
        expect(tester.getRect(group).right, lessThanOrEqualTo(size.width));
        await tester.pumpWidget(const SizedBox());
        await _open(tester, size: size, ku: ku, scene: 4, text: 1.3);
        await tester.tap(find.text(ku ? 'کۆمەڵە' : 'Group'));
        await _run(tester, 500);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('the code follows the choices, and can be copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    await _open(tester, scene: 4);
    expect(find.byType(MeltSlideToConfirm), findsOneWidget);
    await tester.tap(find.text('Button'));
    await tester.tap(find.text('72'));
    await tester.tap(find.bySemanticsLabel('Cobalt'));
    await _run(tester, 800);
    final button = tester.widget<MeltActionButton>(find.byType(MeltActionButton));
    expect(button.size, MeltSize.xl);
    expect(button.color, Recipe.colors[2]);
    await tester.tap(find.text('Copy'));
    await _run(tester, 200);
    expect(copied, '''
MeltActionButton(
  label: 'Send',
  size: MeltSize.xl,
  color: const Color(0xFF1238E6),
  resetAfter: const Duration(seconds: 2),
  onAction: send,
)''');
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('the home is lit, searched and looked after', (tester) async {
    await _open(tester, scene: 3);
    expect(find.text('The lamp is on'), findsOneWidget);
    await tester.tap(find.byType(MeltSwitch));
    await _run(tester, 1500);
    expect(find.text('The lamp is off'), findsOneWidget);
    // Turning up the light turns on the lamp.
    await tester.timedDrag(
      find.byType(MeltSlider),
      const Offset(80, 0),
      const Duration(milliseconds: 300),
    );
    await _run(tester, 1500);
    expect(find.text('The lamp is on'), findsOneWidget);

    await tester.tap(find.text('Bedroom'));
    await _run(tester, 1500);
    await tester.tap(find.text('Living room'));
    await _run(tester, 1500);
    expect(find.text('Living room'), findsOneWidget);

    await tester.tap(find.byType(MeltSearch));
    await _run(tester, 1000);
    await tester.enterText(find.byType(EditableText), 'kit');
    await _run(tester, 1500);
    expect(find.text('Kitchen'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('Messages')));
    await _run(tester, 1500);
    await tester.tap(find.text('Close it'));
    await _run(tester, 1500);
    expect(find.text('The door is closed'), findsOneWidget);
    expect(find.text('The front door is open.'), findsNothing);
    await _run(tester, 6000);
    expect(find.text('The door is closed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard never covers the search', (tester) async {
    for (final (size, keys) in const [
      (Size(360, 640), 300.0),
      (Size(393, 852), 336.0),
      (Size(852, 393), 210.0),
      (Size(1180, 820), 420.0),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await _open(tester, size: size, scene: 3, text: 1.3);
      await tester.tap(find.byType(MeltSearch));
      tester.view.viewInsets = FakeViewPadding(bottom: keys);
      await _run(tester, 1000);
      final field = tester.getRect(find.byType(EditableText));
      expect(field.bottom, lessThan(size.height - keys), reason: '$size');
      expect(field.top, greaterThan(60), reason: '$size');
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = FakeViewPadding.zero;
    }
  });

  testWidgets('a drop can be taken and thrown, and comes to rest', (tester) async {
    await _open(tester);
    final toy = tester.getRect(find.byType(GlassToy));
    final state = tester.state<GlassToyState>(find.byType(GlassToy));
    final from = state.places.first;
    await tester.flingFrom(toy.topLeft + from, const Offset(-120, 20), 900);
    await _run(tester, 3000);
    expect((state.places.first - from).distance, greaterThan(60));
    expect((Offset.zero & toy.size).contains(state.places.first), isTrue);
  });

  testWidgets('nothing runs at rest', (tester) async {
    for (final scene in [null, 0, 1, 2, 3, 4]) {
      await tester.pumpWidget(const SizedBox());
      await _open(tester, scene: scene);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'scene $scene');
      expect(tester.binding.transientCallbackCount, 0, reason: 'scene $scene');
    }
  });

  testWidgets('reduced motion is respected', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester, scene: 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    expect(find.text('18:42'), findsOneWidget);
    await _run(tester, 100);
    expect(tester.binding.transientCallbackCount, 0);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
