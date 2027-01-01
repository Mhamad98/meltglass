import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// How a [MeltSpring] moves.
@immutable
class MeltSpringSpec {
  /// Creates a spring that moves at [speed] and settles by [damping].
  const MeltSpringSpec(this.speed, [this.damping = 1])
    : assert(speed > 0),
      assert(damping > 0 && damping <= 1);

  /// Angular frequency in radians per second. Higher is quicker.
  final double speed;

  /// 1 lands without a bounce, lower values overshoot.
  final double damping;
}

/// One value that moves like a mass on a spring.
///
/// Springs are solved exactly rather than stepped, so the motion is the same at
/// 60, 90 and 120 Hz and after a dropped frame.
class MeltSpring {
  MeltSpring._(this.value, this.spec) : target = value;

  /// Where the spring is now.
  double value;

  /// Units per second.
  double velocity = 0;

  /// Where the spring is going.
  double target;

  /// How it gets there.
  MeltSpringSpec spec;

  /// Whether the spring has arrived and stopped.
  bool get atRest => value == target && velocity == 0;

  void _snap() {
    value = target;
    velocity = 0;
  }

  void _step(double dt) {
    final w = spec.speed;
    final z = spec.damping;
    final d = value - target;
    final decay = math.exp(-z * w * dt);
    if (z >= 0.9999) {
      final b = velocity + w * d;
      value = target + (d + b * dt) * decay;
      velocity = (velocity - w * b * dt) * decay;
    } else {
      final wd = w * math.sqrt(1 - z * z);
      final b = (velocity + z * w * d) / wd;
      final c = math.cos(wd * dt);
      final s = math.sin(wd * dt);
      final x = (d * c + b * s) * decay;
      value = target + x;
      velocity = decay * wd * (b * c - d * s) - z * w * x;
    }
    final scale = math.max(1.0, target.abs());
    if ((value - target).abs() < 4e-4 * scale && velocity.abs() < 6e-3 * scale) {
      _snap();
    }
  }
}

/// Drives a set of springs from one ticker.
///
/// The ticker runs only while a spring moves. At rest a control costs nothing:
/// no ticks, no repaints.
class MeltMotion extends ChangeNotifier {
  /// Creates a motion driven by [vsync].
  MeltMotion({required TickerProvider vsync, this.onStep}) {
    _ticker = vsync.createTicker(_tick);
  }

  /// Called before the springs move, with the seconds since the last frame, to
  /// retarget springs that follow other springs.
  final void Function(double dt)? onStep;

  final List<MeltSpring> _springs = [];
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _reduced = false;

  /// With reduced motion every spring jumps straight to its target.
  bool get reduced => _reduced;
  set reduced(bool value) {
    if (_reduced == value) return;
    _reduced = value;
    if (value && isMoving) _settle();
  }

  /// Whether any spring is moving.
  bool get isMoving => _ticker.isActive;

  /// Adds a spring that starts at rest at [value].
  MeltSpring spring(double value, MeltSpringSpec spec) {
    final s = MeltSpring._(value, spec);
    _springs.add(s);
    return s;
  }

  /// Stops driving [s], for a part that is gone.
  void forget(MeltSpring s) => _springs.remove(s);

  /// Sends [s] to [target], optionally with a new [spec].
  void to(MeltSpring s, double target, [MeltSpringSpec? spec]) {
    s.target = target;
    if (spec != null) s.spec = spec;
    _wake();
  }

  /// Puts [s] at [value] at once.
  void jump(MeltSpring s, double value) {
    s
      ..target = value
      .._snap();
    _wake();
  }

  /// Gives [s] a push of [velocity] units per second.
  void kick(MeltSpring s, double velocity) {
    if (_reduced) return;
    s.velocity += velocity;
    _wake();
  }

  void _wake() {
    if (_reduced) {
      _settle();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _settle() {
    if (_ticker.isActive) _ticker.stop();
    // Twice, so that a spring following another one arrives as well.
    for (var i = 0; i < 2; i++) {
      for (final s in _springs) {
        s._snap();
      }
      onStep?.call(0);
    }
    for (final s in _springs) {
      s._snap();
    }
    notifyListeners();
  }

  void _tick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.064);
    _last = now;
    onStep?.call(dt);
    var moving = false;
    for (final s in _springs) {
      if (s.atRest) continue;
      s._step(dt);
      moving |= !s.atRest;
    }
    notifyListeners();
    if (!moving) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// Eases [v] from 0 at [a] to 1 at [b].
double smooth(double a, double b, double v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Straight interpolation that may overshoot.
double mix(double a, double b, double t) => a + (b - a) * t;
