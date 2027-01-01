import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

class _Pad extends StatefulWidget {
  const _Pad({super.key, this.enabled = true, this.onTap, this.onCancel});
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback? onCancel;
  @override
  State<_Pad> createState() => _PadState();
}

class _PadState extends State<_Pad> with SingleTickerProviderStateMixin {
  late final motion = MeltMotion(vsync: this);
  late final touch = MeltTouch(motion);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MeltTouchArea(
    touch: touch,
    enabled: widget.enabled,
    onTap: widget.onTap,
    onCancel: widget.onCancel,
    child: ListenableBuilder(
      listenable: motion,
      builder: (context, _) => const SizedBox(width: 120, height: 48),
    ),
  );
}

Widget _host(Widget? child, {bool still = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

void main() {
  final pad = find.byType(_Pad);
  _PadState of(WidgetTester t) => t.state(pad);
  const rest = Rect.fromLTWH(0, 0, 120, 48);

  testWidgets('glass follows the finger, never further than its reach', (tester) async {
    await tester.pumpWidget(_host(const _Pad()));
    final finger = await tester.startGesture(tester.getCenter(pad));
    await finger.moveBy(const Offset(20, 0));
    await tester.pumpAndSettle();
    final touch = of(tester).touch;
    final near = touch.pull.dx;
    expect(near, greaterThan(3));
    final drawn = touch.shape(rest);
    expect(drawn.right - rest.right, greaterThan(rest.left - drawn.left));

    await finger.moveBy(const Offset(900, 0));
    await tester.pumpAndSettle();
    expect(touch.pull.dx, greaterThan(near));
    expect(touch.pull.dx, lessThanOrEqualTo(touch.reach));
    expect(touch.trail.dx, lessThan(touch.pull.dx));

    await finger.up();
    await tester.pumpAndSettle();
    expect(touch.pull, Offset.zero);
    expect(touch.shape(rest), rest);
    expect(touch.light(48), isNull);
    expect(of(tester).motion.isMoving, isFalse);
  });

  testWidgets('light starts under the finger and spreads when let go', (tester) async {
    await tester.pumpWidget(_host(const _Pad()));
    final finger = await tester.startGesture(tester.getTopLeft(pad) + const Offset(30, 20));
    await tester.pumpAndSettle();
    final touch = of(tester).touch;
    final held = touch.light(48)!;
    expect(held.center, const Offset(30, 20));
    await finger.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 60));
    final after = touch.light(48)!;
    expect(after.radius, greaterThan(held.radius));
    expect(after.amount, lessThan(held.amount));
    await tester.pumpAndSettle();
  });

  testWidgets('a wandering tap counts on the glass and not far away', (tester) async {
    var taps = 0, cancels = 0;
    await tester.pumpWidget(_host(_Pad(onTap: () => taps++, onCancel: () => cancels++)));
    var finger = await tester.startGesture(tester.getCenter(pad));
    await finger.moveBy(const Offset(50, 10));
    await finger.up();
    expect((taps, cancels), (1, 0));
    finger = await tester.startGesture(tester.getCenter(pad));
    await finger.moveBy(const Offset(0, 150));
    await finger.up();
    expect((taps, cancels), (1, 1));
    await tester.pumpAndSettle();
  });

  testWidgets('scrolling takes the finger over', (tester) async {
    var taps = 0, cancels = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      _host(
        SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              const SizedBox(height: 300),
              _Pad(onTap: () => taps++, onCancel: () => cancels++),
              const SizedBox(height: 900),
            ],
          ),
        ),
      ),
    );
    final finger = await tester.startGesture(tester.getCenter(pad));
    await tester.pump(const Duration(milliseconds: 150));
    expect(of(tester).touch.isHeld, isTrue);
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    await finger.up();
    await tester.pumpAndSettle();
    expect((taps, cancels), (0, 1));
    expect(scroll.offset, greaterThan(20));
    expect(of(tester).touch.pull, Offset.zero);
  });

  testWidgets('a mouse lights the glass without pressing it', (tester) async {
    await tester.pumpWidget(_host(const _Pad()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(pad));
    await tester.pumpAndSettle();
    final touch = of(tester).touch;
    expect(touch.light(48), isNotNull);
    expect(touch.isHeld, isFalse);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(touch.light(48), isNull);
    await mouse.removePointer();
  });

  for (final still in [false, true]) {
    testWidgets('disabled or removed under the finger, still: $still', (tester) async {
      var cancels = 0;
      const key = ValueKey('pad');
      Widget page({required bool enabled}) => _host(
        StatefulBuilder(
          builder: (context, set) =>
              _Pad(key: key, enabled: enabled, onCancel: () => set(() => cancels++)),
        ),
        still: still,
      );
      await tester.pumpWidget(page(enabled: true));
      await tester.startGesture(tester.getCenter(pad));
      await tester.pump();
      await tester.pumpWidget(page(enabled: false));
      await tester.pumpAndSettle();
      expect(cancels, 1);
      expect(of(tester).touch.isHeld, isFalse);

      await tester.pumpWidget(_host(_Pad(key: UniqueKey()), still: still));
      await tester.startGesture(tester.getCenter(pad));
      await tester.pump();
      await tester.pumpWidget(_host(null, still: still));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with reduced motion there is light but no movement', (tester) async {
    await tester.pumpWidget(_host(const _Pad(), still: true));
    final finger = await tester.startGesture(tester.getCenter(pad));
    await finger.moveBy(const Offset(40, 0));
    await tester.pump();
    final touch = of(tester).touch;
    expect(touch.pull, Offset.zero);
    expect(touch.shape(rest), rest);
    expect(touch.light(48), isNotNull);
    await finger.up();
    await tester.pump();
    expect(touch.light(48), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets('the held part leads, ${direction.name}', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Directionality(
            textDirection: direction,
            child: Center(
              child: MeltActionButton(
                label: 'Go',
                icon: const SizedBox.square(key: ValueKey('mark'), dimension: 12),
                onAction: () {},
              ),
            ),
          ),
        ),
      );
      final button = find.byType(MeltActionButton);
      final mark = find.byKey(const ValueKey('mark'));
      final label = find.text('Go');
      for (final onDrop in [true, false]) {
        await tester.pumpAndSettle();
        final box = tester.getRect(button);
        final text = tester.getCenter(label).dy;
        final drop = tester.getCenter(mark).dy;
        final finger = await tester.startGesture(tester.getCenter(onDrop ? mark : label));
        await finger.moveBy(const Offset(0, 120));
        await tester.pumpAndSettle();
        final textBy = tester.getCenter(label).dy - text;
        final dropBy = tester.getCenter(mark).dy - drop;
        expect(textBy, greaterThan(1));
        expect(dropBy, greaterThan(1));
        expect(onDrop ? dropBy > textBy : textBy > dropBy, isTrue);
        // The page around it stays where it is.
        expect(tester.getRect(button).top, box.top);
        await finger.up();
        await tester.pumpAndSettle();
        expect(
          tester.state<MeltActionButtonState>(button).state,
          MeltActionState.idle,
          reason: 'let go far away',
        );
      }
    });
  }

  testWidgets('a slide that is only touched goes back to rest', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 300,
          child: MeltSlideToConfirm(label: 'Slide', hint: false, onConfirm: () => done++),
        ),
      ),
    );
    await tester.tapAt(tester.getTopLeft(find.byType(MeltSlideToConfirm)) + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(done, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
