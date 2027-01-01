import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

Widget host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  MediaQueryData media = const MediaQueryData(),
  double? width = 320,
}) => MediaQuery(
  data: media,
  child: Directionality(
    textDirection: direction,
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Center(
        child: SizedBox(
          width: width,
          child: Center(child: child),
        ),
      ),
    ),
  ),
);

void main() {
  setUp(() {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });

  group('MeltActionButton', () {
    final button = find.byType(MeltActionButton);
    MeltActionButtonState stateOf(WidgetTester t) => t.state(button);

    testWidgets('the success can be read, whatever colour the label had', (tester) async {
      await tester.pumpWidget(
        host(
          MeltActionButton(
            label: 'Send',
            successLabel: 'Sent',
            color: const Color(0xFFFF6B57),
            foreground: const Color(0xFF06302A),
            successColor: const Color(0xFF0E7355),
            resetAfter: null,
            onAction: () {},
          ),
        ),
      );
      Color ink(String text) => tester.widget<Text>(find.text(text).first).style!.color!;
      expect(ink('Send'), const Color(0xFF06302A));
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(ink('Sent').computeLuminance(), greaterThan(0.8));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

    testWidgets('runs once, then shows the success', (tester) async {
      final work = Completer<void>();
      var runs = 0;
      await tester.pumpWidget(
        host(
          MeltActionButton(
            label: 'Pay',
            pendingLabel: 'Paying',
            successLabel: 'Paid',
            onAction: () {
              runs++;
              return work.future;
            },
          ),
        ),
      );
      await tester.pump();
      final apart = tester.getSize(button).width;

      await tester.tap(button);
      await tester.pump(const Duration(seconds: 1));
      expect(stateOf(tester).state, MeltActionState.pending);
      expect(find.text('Paying'), findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      expect(runs, 1);

      work.complete();
      await tester.pumpAndSettle();
      expect(stateOf(tester).state, MeltActionState.success);
      expect(find.text('Paid'), findsOneWidget);
      expect(tester.getSize(button).width, lessThan(apart));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a failure can be tried again', (tester) async {
      Object? caught;
      var fail = true;
      await tester.pumpWidget(
        host(
          MeltActionButton(
            label: 'Pay',
            errorLabel: 'Try again',
            onError: (e, _) => caught = e,
            onAction: () {
              if (fail) throw StateError('no');
            },
          ),
        ),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(caught, isStateError);
      expect(stateOf(tester).state, MeltActionState.error);
      expect(find.text('Try again'), findsOneWidget);
      fail = false;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(stateOf(tester).state, MeltActionState.success);
    });

    testWidgets('reset drops the running action', (tester) async {
      final work = Completer<void>();
      await tester.pumpWidget(host(MeltActionButton(label: 'Pay', onAction: () => work.future)));
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 100));
      stateOf(tester).reset();
      work.complete();
      await tester.pumpAndSettle();
      expect(stateOf(tester).state, MeltActionState.idle);
    });

    testWidgets('resets by itself after a while', (tester) async {
      await tester.pumpWidget(
        host(
          MeltActionButton(label: 'Pay', resetAfter: const Duration(seconds: 2), onAction: () {}),
        ),
      );
      await tester.tap(button);
      await tester.pump(const Duration(seconds: 1));
      expect(stateOf(tester).state, MeltActionState.success);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(stateOf(tester).state, MeltActionState.idle);
    });

    testWidgets('can go away while the action runs', (tester) async {
      final work = Completer<void>();
      await tester.pumpWidget(host(MeltActionButton(label: 'Pay', onAction: () => work.future)));
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox());
      work.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a cancelled press does nothing', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(MeltActionButton(label: 'Pay', onAction: () => runs++)));
      final touch = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 200));
      await touch.cancel();
      await tester.pumpAndSettle();
      expect(runs, 0);
      expect(stateOf(tester).state, MeltActionState.idle);
    });

    testWidgets('works from the keyboard and says what it is', (tester) async {
      final semantics = tester.ensureSemantics();
      var runs = 0;
      await tester.pumpWidget(
        host(MeltActionButton(label: 'Pay', autofocus: true, onAction: () => runs++)),
      );
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Pay')),
        isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(runs, 1);
      semantics.dispose();
    });

    testWidgets('disabled ignores presses', (tester) async {
      var runs = 0;
      await tester.pumpWidget(
        host(MeltActionButton(label: 'Pay', enabled: false, onAction: () => runs++)),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(runs, 0);
    });

    testWidgets('fits a narrow place and an intrinsic one', (tester) async {
      await tester.pumpWidget(
        host(width: 120, MeltActionButton(label: 'A label far too long for this', onAction: () {})),
      );
      expect(tester.getSize(button).width, 120);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        host(
          IntrinsicWidth(
            child: MeltActionButton(label: 'Pay', onAction: () {}),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(button).width, greaterThan(80));
    });

    testWidgets('mirrors in right-to-left', (tester) async {
      await tester.pumpWidget(
        host(
          direction: TextDirection.rtl,
          MeltActionButton(label: 'ناردن', onAction: () {}),
        ),
      );
      final box = tester.getRect(button);
      // The droplet is on the left, so the text sits right of the middle.
      expect(tester.getCenter(find.text('ناردن')).dx, greaterThan(box.center.dx));
    });
  });

  group('MeltSlideToConfirm', () {
    final slide = find.byType(MeltSlideToConfirm);

    Future<void> drag(WidgetTester tester, double by, {bool rtl = false}) async {
      final r = tester.getRect(slide);
      final from = Offset(rtl ? r.right - 28 : r.left + 28, r.center.dy);
      final touch = await tester.startGesture(from);
      for (var i = 0; i < 10; i++) {
        await touch.moveBy(Offset((rtl ? -by : by) / 10, 0));
        await tester.pump(const Duration(milliseconds: 60));
      }
      // Hold still, so that this is no flick.
      await tester.pump(const Duration(milliseconds: 200));
      await touch.up();
    }

    Widget make(FutureOr<void> Function() onConfirm, {Duration? resetAfter}) => MeltSlideToConfirm(
      label: 'Slide',
      pendingLabel: 'Working',
      successLabel: 'Done',
      errorLabel: 'Again',
      hint: false,
      resetAfter: resetAfter,
      onError: (_, _) {},
      onConfirm: onConfirm,
    );

    testWidgets('confirms at the end', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(make(() => runs++)));
      await drag(tester, 290);
      await tester.pumpAndSettle();
      expect(runs, 1);
      expect(find.text('Done'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the instruction reads on the track, the status on the page', (tester) async {
      Color? colorOf(String text) => tester.widget<Text>(find.text(text).first).style!.color;
      await tester.pumpWidget(
        host(
          MeltTheme(
            brightness: Brightness.dark,
            child: MeltSlideToConfirm(
              label: 'Slide',
              successLabel: 'Done',
              trackColor: const Color(0xFFFFB300),
              hint: false,
              onConfirm: () {},
            ),
          ),
        ),
      );
      expect(colorOf('Slide')!.computeLuminance(), lessThan(0.1));
      final box = tester.getRect(find.byType(MeltSlideToConfirm));
      await tester.dragFrom(box.centerLeft + const Offset(28, 0), Offset(box.width, 0));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(colorOf('Done')!.computeLuminance(), greaterThan(0.8));
    });

    testWidgets('springs back when let go early', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(make(() => runs++)));
      await drag(tester, 140);
      await tester.pumpAndSettle();
      expect(runs, 0);
    });

    testWidgets('only the thumb can be dragged', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(make(() => runs++)));
      await tester.dragFrom(tester.getCenter(slide), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(runs, 0);
    });

    testWidgets('goes the other way in right-to-left', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(direction: TextDirection.rtl, make(() => runs++)));
      await drag(tester, 290, rtl: true);
      await tester.pumpAndSettle();
      expect(runs, 1);
    });

    testWidgets('a failure opens the track again', (tester) async {
      var runs = 0;
      await tester.pumpWidget(
        host(
          make(() {
            runs++;
            throw StateError('no');
          }),
        ),
      );
      await drag(tester, 290);
      await tester.pumpAndSettle();
      expect(find.text('Again'), findsWidgets);
      await drag(tester, 290);
      await tester.pumpAndSettle();
      expect(runs, 2);
    });

    testWidgets('resets by itself and can be used again', (tester) async {
      var runs = 0;
      await tester.pumpWidget(host(make(() => runs++, resetAfter: const Duration(seconds: 1))));
      for (var i = 1; i <= 2; i++) {
        await drag(tester, 290);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(runs, i);
      }
    });

    testWidgets('moves by keyboard and by screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      var runs = 0;
      await tester.pumpWidget(
        host(
          MeltSlideToConfirm(label: 'Slide', hint: false, autofocus: true, onConfirm: () => runs++),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Slide')),
        isSemantics(isSlider: true, value: '10%', hasIncreaseAction: true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(runs, 1);
      semantics.dispose();
    });

    testWidgets('reduced motion still works, and nothing keeps running', (tester) async {
      var runs = 0;
      await tester.pumpWidget(
        host(
          media: const MediaQueryData(disableAnimations: true),
          MeltSlideToConfirm(label: 'Slide', successLabel: 'Done', onConfirm: () => runs++),
        ),
      );
      await drag(tester, 290);
      await tester.pump();
      await tester.pump();
      expect(runs, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the hint sleeps between two nudges', (tester) async {
      await tester.pumpWidget(host(MeltSlideToConfirm(label: 'Slide', onConfirm: () {})));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(milliseconds: 3700));
      expect(tester.hasRunningAnimations, isTrue);
      for (var i = 0; i < 150; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('high contrast and large text', (tester) async {
      await tester.pumpWidget(
        host(
          media: const MediaQueryData(highContrast: true, textScaler: TextScaler.linear(2.4)),
          make(() {}),
        ),
      );
      await drag(tester, 290);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a control is not read as one with the words around it', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            const Text('Total'),
            MeltActionButton(label: 'Pay', onAction: () {}),
            MeltSlideToConfirm(label: 'Slide', hint: false, onConfirm: () {}),
          ],
        ),
      ),
    );
    expect(tester.getSemantics(find.text('Total')), isSemantics(label: 'Total', isButton: false));
    expect(tester.getSemantics(find.byType(MeltActionButton)), isSemantics(label: 'Pay'));
    expect(find.bySemanticsLabel('Pay'), findsOneWidget);
    expect(find.bySemanticsLabel('Total'), findsOneWidget);
    semantics.dispose();
  });
}
