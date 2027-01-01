import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

Widget _app(Widget child, {TextDirection direction = TextDirection.ltr, bool still = false}) =>
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: Directionality(textDirection: direction, child: child!),
      ),
      home: Scaffold(body: Center(child: child)),
    );

/// Holds a value the way an app does.
class _Held<T> extends StatefulWidget {
  const _Held(this.first, this.builder);

  final T first;
  final Widget Function(T value, ValueChanged<T> set) builder;

  @override
  State<_Held<T>> createState() => _HeldState<T>();
}

class _HeldState<T> extends State<_Held<T>> {
  late T value = widget.first;

  @override
  Widget build(BuildContext context) => widget.builder(value, (v) => setState(() => value = v));
}

void _resting(WidgetTester tester) => expect(tester.binding.hasScheduledFrame, isFalse);

void main() {
  group('MeltSwitch', () {
    final it = find.byType(MeltSwitch);

    testWidgets('turns with a tap, and back', (tester) async {
      final seen = <bool>[];
      await tester.pumpWidget(
        _app(
          _Held(
            false,
            (v, set) => MeltSwitch(
              value: v,
              onChanged: (on) {
                seen.add(on);
                set(on);
              },
            ),
          ),
        ),
      );
      await tester.tap(it);
      await tester.pumpAndSettle();
      await tester.tap(it);
      await tester.pumpAndSettle();
      expect(seen, [true, false]);
      _resting(tester);
    });

    for (final direction in TextDirection.values) {
      testWidgets('follows the finger, ${direction.name}', (tester) async {
        final seen = <bool>[];
        final ahead = direction == TextDirection.ltr ? 1.0 : -1.0;
        await tester.pumpWidget(
          _app(
            direction: direction,
            _Held(
              false,
              (v, set) => MeltSwitch(
                value: v,
                onChanged: (on) {
                  seen.add(on);
                  set(on);
                },
              ),
            ),
          ),
        );
        await tester.timedDrag(it, Offset(60 * ahead, 0), const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(seen, [true]);
        // Already there: nothing to tell.
        await tester.timedDrag(it, Offset(60 * ahead, 0), const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(seen, [true]);
      });
    }

    testWidgets('goes back when its owner decides against it', (tester) async {
      await tester.pumpWidget(_app(MeltSwitch(value: false, onChanged: (_) {})));
      await tester.tap(it);
      await tester.pumpAndSettle();
      expect(tester.widget<MeltSwitch>(it).value, isFalse);
      _resting(tester);
    });

    testWidgets('speaks, and takes the keyboard', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(_Held(false, (v, set) => MeltSwitch(value: v, label: 'Lamp', onChanged: set))),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Lamp')),
        isSemantics(label: 'Lamp', hasToggledState: true, isToggled: false, hasTapAction: true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(tester.widget<MeltSwitch>(it).value, isTrue);
      semantics.dispose();
    });

    testWidgets('without a callback it does nothing', (tester) async {
      await tester.pumpWidget(_app(const MeltSwitch(value: true, onChanged: null)));
      await tester.tap(it);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('MeltSlider', () {
    final it = find.byType(MeltSlider);
    double valueOf(WidgetTester tester) => tester.widget<MeltSlider>(it).value;

    Widget slider({int? divisions, double first = 0.5, ValueChanged<double>? end}) => SizedBox(
      width: 300,
      child: _Held(
        first,
        (v, set) => MeltSlider(
          value: v,
          label: 'Light',
          divisions: divisions,
          onChanged: set,
          onChangeEnd: end,
        ),
      ),
    );

    for (final direction in TextDirection.values) {
      testWidgets('goes where it is tapped and dragged, ${direction.name}', (tester) async {
        final ended = <double>[];
        await tester.pumpWidget(_app(slider(end: ended.add), direction: direction));
        final box = tester.getRect(it);
        final ltr = direction == TextDirection.ltr;
        await tester.tapAt(
          ltr ? box.centerLeft + const Offset(1, 0) : box.centerRight - const Offset(1, 0),
        );
        await tester.pumpAndSettle();
        expect(valueOf(tester), 0);
        await tester.timedDragFrom(
          ltr ? box.centerLeft + const Offset(18, 0) : box.centerRight - const Offset(18, 0),
          Offset(ltr ? 400 : -400, 0),
          const Duration(milliseconds: 400),
        );
        await tester.pumpAndSettle();
        expect(valueOf(tester), 1);
        expect(ended, [0, 1]);
        _resting(tester);
      });
    }

    testWidgets('keeps to its steps', (tester) async {
      final seen = <double>{};
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 300,
            child: _Held(
              0.0,
              (v, set) => MeltSlider(
                value: v,
                min: 0,
                max: 8,
                divisions: 4,
                onChanged: (v) {
                  seen.add(v);
                  set(v);
                },
              ),
            ),
          ),
        ),
      );
      final box = tester.getRect(it);
      await tester.timedDragFrom(
        box.centerLeft + const Offset(18, 0),
        const Offset(300, 0),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(seen, {2, 4, 6, 8});
    });

    testWidgets('speaks, and takes the keyboard', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(slider(divisions: 10), direction: TextDirection.rtl));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Light')),
        isSemantics(
          label: 'Light',
          value: '50%',
          increasedValue: '60%',
          decreasedValue: '40%',
          isSlider: true,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      // To the left is forward on a right-to-left page.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(valueOf(tester), closeTo(0.6, 1e-9));
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(valueOf(tester), 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(valueOf(tester), 1);
      semantics.dispose();
    });

    testWidgets('leaves scrolling to the page', (tester) async {
      await tester.pumpWidget(_app(ListView(children: [slider(), const SizedBox(height: 2000)])));
      await tester.drag(it, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(valueOf(tester), 0.5);
      expect(tester.getTopLeft(it).dy, lessThan(0));
      _resting(tester);
    });
  });

  group('MeltBadge', () {
    String said(WidgetTester tester) =>
        tester.getSemantics(find.byType(MeltBadge)).getSemanticsData().label;

    testWidgets('comes, counts and goes', (tester) async {
      final semantics = tester.ensureSemantics();
      Widget badge(int n) => _app(MeltBadge(count: n, child: const Text('Mail')));
      await tester.pumpWidget(badge(0));
      expect(said(tester), 'Mail');
      await tester.pumpWidget(badge(3));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(said(tester), 'Mail\n3');
      await tester.pumpWidget(badge(120));
      await tester.pumpAndSettle();
      expect(find.text('99+'), findsOneWidget);
      await tester.pumpWidget(badge(0));
      await tester.pumpAndSettle();
      expect(said(tester), 'Mail');
      _resting(tester);
      semantics.dispose();
    });

    testWidgets('is read after a button too', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          MeltBadge(
            count: 2,
            child: TextButton(onPressed: () {}, child: const Text('Mail')),
          ),
        ),
      );
      expect(said(tester), 'Mail\n2');
      semantics.dispose();
    });

    testWidgets('takes no room and no touches', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          MeltBadge(
            count: 5,
            child: GestureDetector(
              onTap: () => taps++,
              child: const ColoredBox(color: Colors.red, child: SizedBox.square(dimension: 40)),
            ),
          ),
        ),
      );
      final box = tester.getRect(find.byType(MeltBadge));
      expect(box.size, const Size(40, 40));
      await tester.tapAt(box.topRight + const Offset(-2, 2));
      expect(taps, 1);
    });
  });

  group('MeltMenu', () {
    final chosen = <String>[];
    setUp(chosen.clear);

    Widget menu({TextDirection direction = TextDirection.ltr, bool still = false}) => _app(
      direction: direction,
      still: still,
      MeltMenu(
        label: 'Actions',
        items: [
          for (final name in ['Rename', 'Share', 'Hide', 'Remove'])
            MeltMenuItem(
              label: name,
              startsGroup: name == 'Remove',
              destructive: name == 'Remove',
              onPressed: name == 'Hide' ? null : () => chosen.add(name),
            ),
        ],
        builder: (context, menu) => TextButton(onPressed: menu.toggle, child: const Text('More')),
      ),
    );

    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsOneWidget);
    }

    for (final direction in TextDirection.values) {
      testWidgets('runs what is chosen and closes, ${direction.name}', (tester) async {
        await tester.pumpWidget(menu(direction: direction));
        await open(tester);
        await tester.tap(find.text('Share'));
        await tester.pumpAndSettle();
        expect(chosen, ['Share']);
        expect(find.text('Rename'), findsNothing);
        _resting(tester);
      });
    }

    testWidgets('the finger slides to another line', (tester) async {
      await tester.pumpWidget(menu());
      await open(tester);
      final finger = await tester.startGesture(tester.getCenter(find.text('Rename')));
      await tester.pump(const Duration(milliseconds: 120));
      await finger.moveTo(tester.getCenter(find.text('Remove')));
      await tester.pump(const Duration(milliseconds: 120));
      await finger.up();
      await tester.pumpAndSettle();
      expect(chosen, ['Remove']);
    });

    testWidgets('a line without an action stays', (tester) async {
      await tester.pumpWidget(menu());
      await open(tester);
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      expect(chosen, isEmpty);
      expect(find.text('Hide'), findsOneWidget);
    });

    testWidgets('a tap outside, Escape and going back close it', (tester) async {
      await tester.pumpWidget(menu());
      await open(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsNothing);
      await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsNothing);
      await open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsNothing);
      expect(find.text('More'), findsOneWidget);
      expect(chosen, isEmpty);
    });

    testWidgets('takes the keyboard, and gives it back', (tester) async {
      await tester.pumpWidget(menu());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      final before = FocusManager.instance.primaryFocus;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // Over the line that cannot be used.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosen, ['Remove']);
      expect(FocusManager.instance.primaryFocus, before);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosen, ['Remove', 'Share']);
    });

    testWidgets('is there at once with reduced motion', (tester) async {
      await tester.pumpWidget(menu(still: true));
      await tester.tap(find.text('More'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Share'));
      await tester.pump();
      await tester.pump();
      expect(chosen, ['Share']);
      expect(find.text('Rename'), findsNothing);
    });

    testWidgets('stays on the screen at every edge', (tester) async {
      for (final at in [
        Alignment.topLeft,
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: at,
                child: MeltMenu(
                  items: [
                    for (var i = 0; i < 6; i++) MeltMenuItem(label: 'Line $i', onPressed: () {}),
                  ],
                  builder: (context, menu) =>
                      TextButton(onPressed: menu.open, child: const Text('More')),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
        for (final line in ['Line 0', 'Line 5']) {
          final box = tester.getRect(find.text(line));
          expect(screen.contains(box.topLeft) && screen.contains(box.bottomRight), isTrue);
        }
        final button = tester.getRect(find.text('More'));
        expect(tester.getRect(find.text('Line 0')).overlaps(button), isFalse);
      }
    });
  });

  testWidgets('MeltPopover is driven by its controller', (tester) async {
    final controller = MeltPopoverController();
    addTearDown(controller.dispose);
    final told = <bool>[];
    await tester.pumpWidget(
      _app(
        MeltPopover(
          controller: controller,
          onChanged: told.add,
          popover: (context, popover) =>
              const Padding(padding: EdgeInsets.all(20), child: Text('Held for ten minutes')),
          builder: (context, popover) => const Text('Seats'),
        ),
      ),
    );
    controller.open();
    await tester.pumpAndSettle();
    expect(find.text('Held for ten minutes'), findsOneWidget);
    expect(controller.isOpen, isTrue);
    controller.close();
    await tester.pumpAndSettle();
    expect(find.text('Held for ten minutes'), findsNothing);
    expect(told, [true, false]);
    // Taken away while it is open.
    controller.open();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  group('MeltSearch', () {
    final it = find.byType(MeltSearch);

    for (final direction in TextDirection.values) {
      testWidgets('opens, clears and gathers again, ${direction.name}', (tester) async {
        final said = <String>[];
        await tester.pumpWidget(
          _app(
            direction: direction,
            SizedBox(
              width: 300,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: MeltSearch(label: 'Search', onChanged: said.add),
              ),
            ),
          ),
        );
        expect(tester.getSize(it), const Size(48, 48));
        await tester.tap(it);
        await tester.pumpAndSettle();
        expect(tester.getSize(it), const Size(300, 48));
        await tester.enterText(find.byType(EditableText), 'night');
        await tester.pumpAndSettle();
        final box = tester.getRect(it);
        await tester.tapAt(
          direction == TextDirection.ltr
              ? box.centerRight - const Offset(20, 0)
              : box.centerLeft + const Offset(20, 0),
        );
        await tester.pumpAndSettle();
        expect(said, ['night', '']);
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(tester.getSize(it), const Size(48, 48));
        _resting(tester);
      });
    }

    testWidgets('speaks for itself next to other words', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          const Column(
            children: [
              Text('The lamp is on'),
              SizedBox(width: 300, child: MeltSearch(label: 'Search')),
            ],
          ),
        ),
      );
      await tester.tap(find.byType(MeltSurface));
      await tester.pumpAndSettle();
      final field = tester.getSemantics(find.byType(EditableText)).getSemanticsData();
      expect(field.label, isNot(contains('lamp')));
      expect(field.label, contains('Search'));
      semantics.dispose();
    });

    testWidgets('is a drop also where its width is given', (tester) async {
      await tester.pumpWidget(_app(const SizedBox(width: 300, child: MeltSearch(label: 'Search'))));
      final glass = find.descendant(of: it, matching: find.byType(MeltSurface));
      expect(tester.getSize(glass), const Size(48, 48));
      await tester.tapAt(tester.getRect(it).centerRight - const Offset(20, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(glass), const Size(48, 48));
      await tester.tap(glass);
      await tester.pumpAndSettle();
      expect(tester.getSize(glass).width, 300);
    });

    testWidgets('stays open with something in it', (tester) async {
      final text = TextEditingController(text: 'night');
      addTearDown(text.dispose);
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 300,
            child: MeltSearch(label: 'Search', controller: text),
          ),
        ),
      );
      expect(tester.getSize(it).width, 300);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      tester.semantics.tap(find.semantics.byLabel('Clear'));
      await tester.pumpAndSettle();
      expect(text.text, '');
      semantics.dispose();
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS]) {
      testWidgets(
        'words are chosen, copied and pasted, ${platform.name}',
        (tester) async {
          var held = '';
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
            call,
          ) async {
            if (call.method == 'Clipboard.setData') {
              held = (call.arguments as Map)['text'] as String;
            }
            if (call.method == 'Clipboard.getData') return {'text': held};
            if (call.method == 'Clipboard.hasStrings') return {'value': held.isNotEmpty};
            return null;
          });
          addTearDown(
            () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
              SystemChannels.platform,
              null,
            ),
          );
          final text = TextEditingController(text: 'night');
          addTearDown(text.dispose);
          await tester.pumpWidget(
            _app(
              SizedBox(
                width: 300,
                child: MeltSearch(label: 'Search', controller: text),
              ),
            ),
          );
          await tester.tap(find.byType(EditableText));
          await tester.pumpAndSettle();
          final word = tester.getRect(find.byType(EditableText)).centerLeft + const Offset(16, 0);
          if (platform == TargetPlatform.macOS) {
            await tester.tapAt(word, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
          } else {
            final finger = await tester.startGesture(word);
            await tester.pump(const Duration(milliseconds: 600));
            // A lens follows the finger, and leaves with it.
            await finger.moveBy(const Offset(6, 0));
            await tester.pump(const Duration(milliseconds: 50));
            expect(tester.takeException(), isNull);
            await finger.up();
            await tester.pumpAndSettle();
            if (text.selection.isCollapsed) {
              // Where a long press only moves the cursor, two taps take the word.
              await tester.pump(const Duration(seconds: 1));
              await tester.tapAt(word);
              await tester.pump(const Duration(milliseconds: 60));
              await tester.tapAt(word);
            }
          }
          await tester.pumpAndSettle();
          expect(text.selection.textInside(text.text), 'night');
          final overlay = tester
              .state<EditableTextState>(find.byType(EditableText))
              .selectionOverlay!;
          expect(overlay.handlesAreVisible, platform != TargetPlatform.macOS);
          await tester.tap(find.text('Copy'));
          await tester.pumpAndSettle();
          expect(held, 'night');
          expect(find.text('Copy'), findsNothing);

          text.selection = const TextSelection.collapsed(offset: 5);
          await tester.pumpAndSettle();
          tester.state<EditableTextState>(find.byType(EditableText)).showToolbar();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Paste'));
          await tester.pumpAndSettle();
          expect(text.text, 'nightnight');
          await tester.pumpWidget(const SizedBox());
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('says what it waits for until something is written', (tester) async {
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 300,
            child: MeltSearch(label: 'Search', placeholder: 'Songs', stretches: false),
          ),
        ),
      );
      expect(find.text('Songs'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'a');
      await tester.pumpAndSettle();
      expect(find.text('Songs'), findsNothing);
    });
  });

  group('MeltToast', () {
    Future<BuildContext> page(WidgetTester tester) async {
      await tester.pumpWidget(_app(const Text('page')));
      return tester.element(find.text('page'));
    }

    testWidgets('comes, and leaves by itself', (tester) async {
      final context = await page(tester);
      final toast = MeltToast.show(context, 'Saved');
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(toast.isOpen, isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
      await expectLater(toast.closed, completes);
      _resting(tester);
    });

    testWidgets('speaks in the letters of the page below', (tester) async {
      late BuildContext above;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Vazirmatn'),
          home: Builder(
            builder: (context) {
              above = context;
              return const Scaffold(body: Text('page'));
            },
          ),
        ),
      );
      MeltToast.show(above, 'Saved');
      await tester.pumpAndSettle();
      final words = tester.renderObject<RenderParagraph>(find.text('Saved'));
      expect(words.text.style!.fontFamily, 'Vazirmatn');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('can say something else', (tester) async {
      final context = await page(tester);
      final toast = MeltToast.show(context, 'Uploading', duration: null);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      toast.update('Uploaded', duration: const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Uploaded'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Uploaded'), findsNothing);
    });

    testWidgets('only a few at a time', (tester) async {
      final context = await page(tester);
      for (var i = 0; i < 5; i++) {
        MeltToast.show(context, 'Toast $i');
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Toast'), findsNWidgets(MeltToast.most));
      expect(
        tester.getCenter(find.text('Toast 4')).dy,
        lessThan(tester.getCenter(find.text('Toast 3')).dy),
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('Toast'), findsNothing);
    });

    for (final from in MeltToastFrom.values) {
      testWidgets('is flicked back to the ${from.name}', (tester) async {
        final context = await page(tester);
        MeltToast.show(context, 'Saved', duration: null, from: from);
        await tester.pumpAndSettle();
        final up = from == MeltToastFrom.top ? -1.0 : 1.0;
        // Away from its edge it holds on.
        await tester.drag(find.text('Saved'), Offset(0, -60 * up));
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsOneWidget);
        await tester.drag(find.text('Saved'), Offset(0, 50 * up));
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsNothing);
      });
    }

    testWidgets('stays while it is held, and runs its action', (tester) async {
      var undone = 0;
      final context = await page(tester);
      MeltToast.show(context, 'Deleted', action: MeltToastAction('Undo', () => undone++));
      await tester.pumpAndSettle();
      final finger = await tester.startGesture(tester.getCenter(find.text('Deleted')));
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Deleted'), findsOneWidget);
      await finger.up();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undone, 1);
      expect(find.text('Deleted'), findsNothing);
    });

    testWidgets('lets the page be touched', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(GestureDetector(onTap: () => taps++, child: const Text('page'))),
      );
      MeltToast.show(tester.element(find.text('page')), 'Saved');
      await tester.pumpAndSettle();
      await tester.tap(find.text('page'));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });
}
