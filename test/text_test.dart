import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';
import 'package:meltglass/src/widgets/text.dart' show meltKept, meltPieces;

Widget _host(
  String text, {
  bool still = false,
  TextDirection direction = TextDirection.ltr,
  TextAlign align = TextAlign.start,
  double width = 400,
  int? maxLines,
  Color color = const Color(0xFF000000),
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: direction,
    child: Center(
      child: RepaintBoundary(
        key: const ValueKey('page'),
        child: SizedBox(
          width: width,
          child: Center(
            child: MeltText(
              text,
              textAlign: align,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, color: color),
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<Uint8List> _pixels(WidgetTester tester) async {
  final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('page')));
  return (await tester.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData();
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
}

int _ink(Uint8List pixels) {
  var sum = 0;
  for (var i = 3; i < pixels.length; i += 4) {
    sum += pixels[i];
  }
  return sum;
}

void main() {
  List<String> pieces(String text) => [for (final r in meltPieces(text)) r.textInside(text)];

  test('letters come one by one, joined scripts word by word', () {
    expect(pieces('Pay it'), ['P', 'a', 'y ', 'i', 't']);
    expect(pieces('ڕایبکێشە بۆ کڕین'), ['ڕایبکێشە ', 'بۆ ', 'کڕین']);
    expect(pieces('Buy کڕین'), ['B', 'u', 'y ', 'کڕین']);
    // What a reader sees as one letter is never cut.
    expect(pieces('e\u0301👨‍👩‍👧!'), ['e\u0301', '👨‍👩‍👧', '!']);
    expect(pieces(' a  b '), [' ', 'a  ', 'b ']);
    expect(pieces(''), isEmpty);
    for (final text in ['Pay it', ' a  b ', 'Buy کڕین ٢٥', '\n']) {
      expect(pieces(text).join(), text);
    }
  });

  test('what both texts share stays', () {
    Map<int, int> kept(String a, String b) => meltKept(pieces(a), pieces(b));
    expect(kept('Paying', 'Paid').keys, [0, 1]);
    expect(kept('18:42', '19:43').keys, [0, 2, 3]);
    expect(kept('ڕایبکێشە بۆ کڕین', 'ڕایبکێشە بۆ ناردن').keys, [0, 1]);
    expect(kept('Save', 'Like it'), isEmpty);
    // One letter at the end is a coincidence, a few are not.
    expect(kept('Share', 'Like me'), isEmpty);
    expect(kept('9 items', '12 items').length, 5);
    // No piece is used twice.
    final twice = kept('aaa', 'aaaaa');
    expect(twice.values.toSet().length, twice.length);
  });

  for (final (name, direction, texts) in [
    ('latin', TextDirection.ltr, ['Paying', 'Paid', 'x', 'A much longer text than before', '']),
    ('kurdish', TextDirection.rtl, ['ڕایبکێشە بۆ کڕین', 'ڕایبکێشە بۆ ناردن', 'کڕدرا', 'Ok']),
  ]) {
    testWidgets('moves, and ends exactly at the plain text, $name', (tester) async {
      await tester.pumpWidget(_host(texts.first, direction: direction));
      for (final text in texts.skip(1)) {
        await tester.pumpWidget(_host(text, direction: direction));
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump(const Duration(milliseconds: 90));
        await _pixels(tester);
        await tester.pump(const Duration(milliseconds: 440));
        final last = await _pixels(tester);
        await tester.pumpAndSettle();
        final end = await _pixels(tester);
        expect(tester.binding.hasScheduledFrame, isFalse);
        // The last moving frame is already the text at rest.
        final size = end.length ~/ 4;
        expect((_ink(last) - _ink(end)).abs() / size, lessThan(0.6), reason: text);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_host(text, direction: direction));
        expect(await _pixels(tester), end, reason: text);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the layout is that of a plain text', (tester) async {
    await tester.pumpWidget(_host('One'));
    await tester.pumpWidget(_host('Another one'));
    final size = tester.getSize(find.byType(MeltText));
    expect(tester.getSize(find.text('Another one')), size);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(MeltText)), size);
    expect(find.text('One'), findsNothing);
  });

  testWidgets('a screen reader only finds the new text', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host('One'));
    await tester.pumpWidget(_host('Two'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.bySemanticsLabel('Two'), findsOneWidget);
    expect(find.bySemanticsLabel('One'), findsNothing);
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('changed again and again, and taken away half way', (tester) async {
    await tester.pumpWidget(_host('One'));
    for (final text in ['Two', 'Three', 'One', '', 'Twenty', 'Two']) {
      await tester.pumpWidget(_host(text));
      await tester.pump(const Duration(milliseconds: 70));
    }
    await tester.pumpWidget(_host('Two', width: 80));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('long, cut and broken texts', (tester) async {
    final long = 'melting glass ' * 12;
    for (final (from, to, lines) in [
      ('short', long, null),
      (long, 'short', null),
      ('short', long, 1),
      (long, '${long}more', 2),
    ]) {
      for (final align in TextAlign.values) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_host(from, maxLines: lines, align: align, width: 200));
        await tester.pumpWidget(_host(to, maxLines: lines, align: align, width: 200));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpAndSettle();
  });

  testWidgets('a see-through colour stays as see-through', (tester) async {
    const faint = Color(0x80000000);
    await tester.pumpWidget(_host('Paying', color: faint));
    await tester.pumpWidget(_host('Posted', color: faint));
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final pixels = await _pixels(tester);
      var most = 0;
      for (var k = 3; k < pixels.length; k += 4) {
        if (pixels[k] > most) most = pixels[k];
      }
      // Where a kept letter and a liquid one meet there may be a little more.
      expect(most, lessThanOrEqualTo(0x82 + 64));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('with reduced motion it just changes', (tester) async {
    await tester.pumpWidget(_host('One', still: true));
    await tester.pumpWidget(_host('Two', still: true));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
