import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

void main() {
  final nav = GlobalKey<NavigatorState>();
  final stage = find.byType(MeltStage);
  MeltStageState stateOf(WidgetTester t) => t.state(stage);

  Future<void> start(WidgetTester tester, Widget home, {bool still = false}) async {
    await tester.runAsync(Meltglass.precache);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: MeltStage(child: child!),
        ),
        home: Scaffold(body: Center(child: home)),
      ),
    );
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  MeltSweep toNext({VoidCallback? also}) => MeltSweep(
    change: () {
      also?.call();
      nav.currentState!.pushReplacement(
        MeltSweep.route<void>(
          (_) => Scaffold(
            body: Center(
              child: TextButton(onPressed: () => also?.call(), child: const Text('next')),
            ),
          ),
        ),
      );
    },
  );

  testWidgets('turns the page once, and then costs nothing', (tester) async {
    await start(tester, const Text('first'));
    var turns = 0;
    var arrived = false;
    unawaited(stateOf(tester).sweep(toNext(also: () => turns++)).then((_) => arrived = true));
    await frames(tester, 200);
    expect(turns, 0);
    expect(stateOf(tester).isSweeping, isTrue);
    await frames(tester, 200);
    expect(turns, 1);
    expect(arrived, isTrue);
    expect(find.text('next'), findsOneWidget);
    await frames(tester, 3000);
    expect(stateOf(tester).isSweeping, isFalse);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asks for no frame while nothing happens', (tester) async {
    await start(
      tester,
      Column(
        children: [
          MeltActionButton(label: 'Publish', sweep: toNext(), onAction: () {}),
          MeltSlideToConfirm(label: 'Go', hint: false, sweep: toNext(), onConfirm: () {}),
        ],
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
    }
  });

  testWidgets('waits for the work, and lets go when it fails', (tester) async {
    await start(tester, const Text('first'));
    final work = Completer<void>();
    var turns = 0;
    Object? caught;
    unawaited(
      stateOf(tester)
          .sweep(MeltSweep(change: () => turns++), work: () => work.future)
          .catchError((Object e) => caught = e),
    );
    await frames(tester, 600);
    expect(turns, 0);
    work.completeError(StateError('no'));
    await tester.pumpAndSettle();
    expect(caught, isStateError);
    expect(turns, 0);
    expect(stateOf(tester).isSweeping, isFalse);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the new page takes a touch while the wave plays', (tester) async {
    await start(tester, const Text('first'));
    var calls = 0;
    unawaited(stateOf(tester).sweep(toNext(also: () => calls++)));
    await frames(tester, 500);
    expect(stateOf(tester).isSweeping, isTrue);
    await tester.tap(find.text('next'));
    expect(calls, 2);
    await frames(tester, 320);
    expect(stateOf(tester).isSweeping, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('with reduced motion the page just turns', (tester) async {
    await start(tester, const Text('first'), still: true);
    var turns = 0;
    await stateOf(tester).sweep(MeltSweep(change: () => turns++));
    expect(turns, 1);
    expect(stateOf(tester).isSweeping, isFalse);
  });

  testWidgets('a second turn during the first one still changes the page', (tester) async {
    await start(tester, const Text('first'));
    var a = 0;
    var b = 0;
    unawaited(stateOf(tester).sweep(MeltSweep(change: () => a++)));
    await frames(tester, 100);
    unawaited(stateOf(tester).sweep(MeltSweep(change: () => b++)));
    expect(b, 1);
    await tester.pumpAndSettle();
    expect((a, b), (1, 1));
  });

  testWidgets('a change that throws does not leave the old page up', (tester) async {
    await start(tester, const Text('first'));
    unawaited(stateOf(tester).sweep(MeltSweep(change: () => throw StateError('no'))));
    await frames(tester, 400);
    expect(tester.takeException(), isStateError);
    await tester.pumpAndSettle();
    expect(stateOf(tester).isSweeping, isFalse);
  });

  testWidgets('can go away in the middle', (tester) async {
    await start(tester, const Text('first'));
    unawaited(stateOf(tester).sweep(toNext()));
    await frames(tester, 500);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a slide carries the next page in', (tester) async {
    await start(
      tester,
      SizedBox(
        width: 320,
        child: MeltSlideToConfirm(label: 'Go', hint: false, sweep: toNext(), onConfirm: () {}),
      ),
    );
    final slide = find.byType(MeltSlideToConfirm);
    final touch = await tester.startGesture(tester.getTopLeft(slide) + const Offset(28, 28));
    for (var i = 0; i < 10; i++) {
      await touch.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await touch.up();
    await frames(tester, 300);
    expect(find.text('next'), findsNothing);
    await frames(tester, 600);
    expect(find.text('next'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(slide, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a slide let go early gives the page back', (tester) async {
    await start(
      tester,
      SizedBox(
        width: 320,
        child: MeltSlideToConfirm(label: 'Go', hint: false, sweep: toNext(), onConfirm: () {}),
      ),
    );
    final touch = await tester.startGesture(
      tester.getTopLeft(find.byType(MeltSlideToConfirm)) + const Offset(28, 28),
    );
    for (var i = 0; i < 8; i++) {
      await touch.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await touch.up();
    await tester.pumpAndSettle();
    expect(find.text('Go'), findsWidgets);
    expect(stateOf(tester).isSweeping, isFalse);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a button turns the page, or lets it go after a failure', (tester) async {
    var fail = true;
    await start(
      tester,
      MeltActionButton(
        label: 'Publish',
        sweep: toNext(),
        onError: (_, _) {},
        onAction: () async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          if (fail) throw StateError('no');
        },
      ),
    );
    await tester.tap(find.byType(MeltActionButton));
    await tester.pumpAndSettle();
    expect(find.text('next'), findsNothing);
    fail = false;
    await tester.tap(find.byType(MeltActionButton));
    await frames(tester, 1200);
    expect(find.text('next'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('without a stage it says what is missing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MeltActionButton(label: 'Go', sweep: toNext(), onAction: () {}),
      ),
    );
    expect('${tester.takeException()}', contains('MeltStage'));
  });
}
