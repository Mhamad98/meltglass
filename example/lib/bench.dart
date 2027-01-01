// Plays both controls by themselves and prints what each frame cost.
//
//   flutter run --profile -t lib/bench.dart
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:meltglass/meltglass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Meltglass.precache();
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, builder: _stage, home: Bench()));
}

Widget _stage(BuildContext context, Widget? child) => MeltStage(child: child!);

class Bench extends StatefulWidget {
  const Bench({super.key});

  @override
  State<Bench> createState() => _BenchState();
}

class _BenchState extends State<Bench> {
  final _buttons = List.generate(3, (_) => GlobalKey<MeltActionButtonState>());
  final List<ui.FrameTiming> _frames = [];

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
    unawaited(_play());
  }

  void _report(String name) {
    double ms(Duration d) => d.inMicroseconds / 1000;
    if (_frames.isEmpty) {
      debugPrint('BENCH $name: no frames');
      return;
    }
    String line(List<double> v) {
      v.sort();
      final avg = v.reduce((a, b) => a + b) / v.length;
      return 'avg ${avg.toStringAsFixed(2)}  p90 ${v[(v.length * 0.9).floor()].toStringAsFixed(2)}'
          '  worst ${v.last.toStringAsFixed(2)}';
    }

    debugPrint(
      'BENCH $name: ${_frames.length} frames | build ms ${line([for (final f in _frames) ms(f.buildDuration)])}'
      ' | raster ms ${line([for (final f in _frames) ms(f.rasterDuration)])}',
    );
  }

  Future<void> _phase(String name, Duration length, [void Function()? start]) async {
    // A covered window draws nothing, and nothing could be measured.
    while (SchedulerBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    _frames.clear();
    start?.call();
    await Future<void>.delayed(length);
    // Timings arrive in batches, up to a second late.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    _report(name);
    debugPrint(
      'BENCH   tickers ${SchedulerBinding.instance.transientCallbackCount}, '
      'pointer events from outside $_touches, app ${SchedulerBinding.instance.lifecycleState?.name}',
    );
  }

  Future<void> _play() async {
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e.pointer < 900) _touches++;
    });
    debugPrint('BENCH tier ${Meltglass.bestTier.name}');
    await _phase('at rest', const Duration(seconds: 3));
    for (final n in [1, 3]) {
      await _phase('$n melting, then parting', const Duration(seconds: 3), () {
        for (final key in _buttons.take(n)) {
          final box = key.currentContext!.findRenderObject()! as RenderBox;
          _tap(box.localToGlobal(box.size.center(Offset.zero)));
        }
      });
    }
    await _phase('a page turning', const Duration(milliseconds: 3200), () {
      unawaited(
        MeltStage.of(context).sweep(MeltSweep(change: () => setState(() => _turned = !_turned))),
      );
    });
    await _phase('the same again', const Duration(milliseconds: 3200), () {
      unawaited(
        MeltStage.of(context).sweep(MeltSweep(change: () => setState(() => _turned = !_turned))),
      );
    });
    debugPrint('BENCH done');
  }

  int _touches = 0;
  bool _turned = false;
  int _pointer = 900;
  void _tap(Offset at) {
    final id = _pointer++;
    final binding = WidgetsBinding.instance;
    binding
      ..handlePointerEvent(PointerDownEvent(pointer: id, position: at))
      ..handlePointerEvent(PointerUpEvent(pointer: id, position: at));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _turned
              ? const [Color(0xFF101319), Color(0xFF17191E)]
              : const [Color(0xFFFF9500), Color(0xFF0A84FF), Color(0xFFAF52DE)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 24,
          children: [
            for (final key in _buttons)
              MeltActionButton(
                key: key,
                label: 'Deploy to production',
                pendingLabel: 'Deploying',
                successLabel: 'Deployed',
                size: MeltSize.lg,
                haptics: false,
                resetAfter: const Duration(milliseconds: 900),
                onAction: () => Future<void>.delayed(const Duration(milliseconds: 700)),
              ),
          ],
        ),
      ),
    ),
  );
}
