import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

Widget _host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  bool still = false,
  double width = 600,
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: direction,
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          autofocus: true,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: child,
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final group = find.byType(MeltButtonGroup);
  final pressed = <String>[];
  setUp(pressed.clear);

  const dot = SizedBox.square(dimension: 20);
  MeltGroupItem item(String name, {bool on = true, bool icon = true, bool? label}) => MeltGroupItem(
    id: name,
    label: name,
    icon: icon ? dot : null,
    showLabel: label,
    onPressed: on ? () => pressed.add(name) : null,
  );
  MeltButtonGroup of(
    List<MeltGroupItem> items, {
    bool together = false,
    Axis axis = Axis.horizontal,
  }) => MeltButtonGroup(items: items, together: together, axis: axis, label: 'Tools');

  final abc = [item('a'), item('b'), item('c')];

  for (final direction in TextDirection.values) {
    testWidgets('each button runs its own action, ${direction.name}', (tester) async {
      await tester.pumpWidget(_host(of(abc), direction: direction));
      final box = tester.getRect(group);
      expect(box.width, closeTo(3 * 48 + 2 * 48 * 0.17, 0.1));
      await tester.tapAt(box.centerLeft + const Offset(24, 0));
      await tester.tapAt(box.center);
      await tester.tapAt(box.centerRight - const Offset(24, 0));
      await tester.pumpAndSettle();
      expect(pressed, direction == TextDirection.ltr ? ['a', 'b', 'c'] : ['c', 'b', 'a']);
      expect(tester.getRect(group), box);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('the finger slides on to another button', (tester) async {
    await tester.pumpWidget(_host(of(abc)));
    final box = tester.getRect(group);
    final finger = await tester.startGesture(box.centerLeft + const Offset(24, 0));
    await finger.moveTo(box.center);
    await tester.pump(const Duration(milliseconds: 100));
    await finger.moveTo(box.centerRight - const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await finger.up();
    expect(pressed, ['c']);
    await tester.pumpAndSettle();

    // Away from the group it does nothing, and back on it, it does.
    final other = await tester.startGesture(box.center);
    await other.moveTo(box.center + const Offset(0, 200));
    await other.moveTo(box.center);
    await other.up();
    expect(pressed, ['c', 'b']);
    final last = await tester.startGesture(box.center);
    await last.moveTo(box.center + const Offset(0, 200));
    await last.up();
    await tester.pumpAndSettle();
    expect(pressed, ['c', 'b']);
  });

  testWidgets('a button without an action is left alone', (tester) async {
    await tester.pumpWidget(_host(of([item('a'), item('b', on: false), item('c')])));
    final box = tester.getRect(group);
    await tester.tapAt(box.center);
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(box.centerLeft + const Offset(24, 0));
    await finger.moveTo(box.center);
    await finger.up();
    await tester.pumpAndSettle();
    expect(pressed, isEmpty);
  });

  testWidgets('the keyboard takes the group as one stop', (tester) async {
    final after = FocusNode();
    addTearDown(after.dispose);
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            of([item('a'), item('b', on: false), item('c')]),
            Focus(focusNode: after, child: const SizedBox(width: 10, height: 10)),
          ],
        ),
      ),
    );
    Future<void> key(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pumpAndSettle();
    }

    await key(LogicalKeyboardKey.tab);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.arrowRight);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.arrowRight);
    await key(LogicalKeyboardKey.home);
    await key(LogicalKeyboardKey.enter);
    await key(LogicalKeyboardKey.end);
    await key(LogicalKeyboardKey.tab);
    expect(pressed, ['a', 'c', 'a']);
    expect(after.hasFocus, isTrue);
  });

  testWidgets('screen readers find a group of buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(of([item('a'), item('b', on: false)])));
    expect(find.bySemanticsLabel('Tools'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('a')),
      matchesSemantics(
        label: 'a',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('b')),
      matchesSemantics(label: 'b', isButton: true, hasEnabledState: true),
    );
    tester.semantics.tap(find.semantics.byLabel('a'));
    expect(pressed, ['a']);
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  for (final still in [false, true]) {
    testWidgets('items come and go, still: $still', (tester) async {
      await tester.pumpWidget(_host(of([abc[0], abc[2]]), still: still));
      final two = tester.getSize(group).width;
      await tester.pumpWidget(_host(of(abc), still: still));
      await tester.pumpAndSettle();
      final three = tester.getSize(group).width;
      expect(three, greaterThan(two + 48));

      await tester.pumpWidget(_host(of([abc[0], abc[2]]), still: still));
      // On its way out it can no longer be pressed.
      if (!still) expect(tester.getSize(group).width, closeTo(three, 0.5));
      await tester.tapAt(tester.getCenter(group));
      await tester.pumpAndSettle();
      expect(pressed, isNot(contains('b')));
      expect(tester.getSize(group).width, closeTo(two, 0.01));

      // Gone and back again before it had left.
      await tester.pumpWidget(_host(of(abc), still: still));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(_host(of([abc[1]]), still: still));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(_host(of([abc[2], abc[1], abc[0]]), still: still));
      await tester.pumpAndSettle();
      expect(tester.getSize(group).width, closeTo(three, 0.01));
      pressed.clear();
      await tester.tapAt(tester.getRect(group).centerLeft + const Offset(20, 0));
      expect(pressed, ['c']);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('never more glass than one surface can hold', (tester) async {
    List<MeltGroupItem> eight(String from) => [for (var i = 0; i < 8; i++) item('$from$i')];
    await tester.pumpWidget(_host(of(eight('a'))));
    await tester.pumpWidget(_host(of(eight('b'))));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(of([item('b3')])));
    await tester.pumpAndSettle();
    expect(tester.getSize(group).width, closeTo(48, 0.01));
  });

  testWidgets('a touch right after a change, before the next frame', (tester) async {
    late StateSetter set;
    var items = [abc[0]];
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return of(items);
          },
        ),
        still: true,
      ),
    );
    await tester.tapAt(tester.getCenter(group));
    set(() => items = abc);
    await tester.tapAt(tester.getCenter(group));
    await tester.pumpAndSettle();
    expect(pressed, ['a', 'a']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('taken away while it is held', (tester) async {
    await tester.pumpWidget(_host(of(abc)));
    final finger = await tester.startGesture(tester.getCenter(group));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(_host(of([abc[0], abc[2]])));
    await tester.pump(const Duration(milliseconds: 50));
    await finger.up();
    await tester.pumpAndSettle();
    expect(pressed, isEmpty);
    await tester.startGesture(tester.getCenter(group));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('together it is one body without gaps', (tester) async {
    await tester.pumpWidget(_host(of(abc)));
    await tester.pumpWidget(_host(of(abc, together: true)));
    await tester.pumpAndSettle();
    expect(tester.getSize(group).width, closeTo(3 * 48, 0.01));
    await tester.tapAt(tester.getCenter(group));
    expect(pressed, ['b']);
    await tester.pumpAndSettle();
  });

  testWidgets('a stack is as wide as its widest button', (tester) async {
    await tester.pumpWidget(_host(of([item('a'), item('long', icon: false)], axis: Axis.vertical)));
    final box = tester.getRect(group);
    expect(box.height, closeTo(2 * 48 + 48 * 0.17, 0.1));
    expect(box.width, greaterThan(60));
    await tester.tapAt(box.bottomCenter - const Offset(0, 20));
    expect(pressed, ['long']);
    await tester.pumpAndSettle();
  });

  testWidgets('with too little room only the labels get shorter', (tester) async {
    await tester.pumpWidget(
      _host(of([item('a'), item('a rather long label', label: true), item('c')]), width: 220),
    );
    final box = tester.getRect(group);
    expect(box.width, 220);
    await tester.tapAt(box.centerRight - const Offset(20, 0));
    expect(pressed, ['c']);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mouse makes the others lean in, and leaves no trace', (tester) async {
    await tester.pumpWidget(_host(of(abc)));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(group));
    await tester.pumpAndSettle();
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await mouse.removePointer();
  });
}
