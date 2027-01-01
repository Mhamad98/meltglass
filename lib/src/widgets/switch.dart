import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/motion.dart';
import '../engine/surface.dart';
import 'common.dart';
import 'thumb.dart';

/// Turns one thing on and off.
///
/// The thumb does not slide across: it pours. A drop of it runs ahead to the
/// other side, the rest follows through a neck, and the colour comes along.
/// It can be tapped, or taken over by the finger.
///
/// ```dart
/// MeltSwitch(
///   value: lamp,
///   label: 'Lamp',
///   onChanged: (on) => setState(() => lamp = on),
/// )
/// ```
class MeltSwitch extends StatefulWidget {
  /// Creates a switch. Without [onChanged] it cannot be used.
  const MeltSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.size = MeltSize.sm,
    this.color = const Color(0xFF1FB866),
    this.trackColor,
    this.haptics = true,
  });

  /// Whether it is on.
  final bool value;

  /// Called with the new value when it is turned.
  final ValueChanged<bool>? onChanged;

  /// What it turns on, for screen readers.
  final String? label;

  /// How tall it is, with the room a finger needs.
  final MeltSize size;

  /// Colours the track while it is on.
  final Color color;

  /// Colours the track while it is off.
  final Color? trackColor;

  /// Whether a turn is felt as well as seen.
  final bool haptics;

  @override
  State<MeltSwitch> createState() => _MeltSwitchState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(FlagProperty('value', value: value, ifTrue: 'on', ifFalse: 'off'))
      ..add(FlagProperty('enabled', value: onChanged != null, ifFalse: 'disabled'));
  }
}

class _MeltSwitchState extends State<MeltSwitch> with SingleTickerProviderStateMixin {
  static const _pour = MeltSpringSpec(27, 0.8);

  late final MeltMotion _motion = MeltMotion(
    vsync: this,
    onStep: (_) => _tail.target = _lead.value,
  );

  /// The drop that runs ahead, and what follows it. Both from 0 (off) to 1 (on).
  late final MeltSpring _lead = _motion.spring(widget.value ? 1 : 0, _pour);
  late final MeltSpring _tail = _motion.spring(widget.value ? 1 : 0, const MeltSpringSpec(15));
  late final MeltSpring _hold = _motion.spring(0, const MeltSpringSpec(22, 0.6));

  bool _focused = false;
  bool _dragging = false;
  double _raw = 0;

  bool get _enabled => widget.onChanged != null;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  double get _h => widget.size.height * 0.76;
  Size get _track => Size(_h * 1.92, _h);
  double get _travel => _track.width - _h;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(MeltSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_dragging) _rest();
    if (!_enabled && oldWidget.onChanged != null) {
      _dragging = false;
      _motion.to(_hold, 0);
      _rest();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _rest() => _motion.to(_lead, widget.value ? 1 : 0, _pour);

  void _turn(bool on) {
    _motion
      ..to(_hold, 0)
      ..to(_lead, on ? 1 : 0, _pour);
    if (on == widget.value || !_enabled) return;
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    widget.onChanged!(on);
    // If the owner has decided against it, it runs back.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dragging) _rest();
    });
  }

  void _letGo() {
    _dragging = false;
    _motion.to(_hold, 0);
    _rest();
  }

  void _start(DragStartDetails d) {
    _dragging = true;
    _raw = _lead.target;
    _motion.to(_hold, 1);
  }

  void _update(DragUpdateDetails d) {
    if (!_dragging) return;
    final was = _raw > 0.5;
    _raw += d.primaryDelta! * (_rtl ? -1 : 1) / _travel;
    if (was != (_raw > 0.5) && widget.haptics) unawaited(HapticFeedback.selectionClick());
    _motion.to(_lead, _raw.clamp(0.0, 1.0), Springs.drag);
  }

  void _end(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final speed = d.primaryVelocity! * (_rtl ? -1 : 1);
    _turn(speed.abs() > 300 ? speed > 0 : _raw > 0.5);
  }

  MeltFrame _frame(Size size, ThumbGlass glass) {
    final r = _h / 2;
    final origin = Offset((size.width - _track.width) / 2, size.height / 2);
    final hold = _hold.value;
    Offset at(double p) {
      final x = r + _travel * p;
      return origin + Offset(_rtl ? _track.width - x : x, 0);
    }

    final apart = ((_lead.value - _tail.value).abs() * _travel / r).clamp(0.0, 1.0);
    final full = (r - _h * 0.085) * 2 * (1 + 0.2 * hold);
    final head = full * (1 - 0.2 * apart);
    final rest = full * (1 - 0.52 * apart);
    return MeltFrame(
      body: Rect.fromCenter(center: at(_lead.value), width: head * 1.06, height: head),
      radius: full,
      drops: [if (apart > 0.02) MeltDrop(at(_tail.value), Size.square(rest))],
      melt: r * 0.62 * apart,
      material: glass.at(math.max(hold, apart * 0.3)),
      opacity: _enabled ? 1 : 0.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MeltTheme.brightnessOf(context);
    final off =
        widget.trackColor ??
        (brightness == Brightness.dark ? const Color(0x3DFFFFFF) : const Color(0x24101828));
    final glass = ThumbGlass(brightness, _h);
    final width = math.max(_track.width, widget.size.height);

    return Semantics(
      container: true,
      toggled: widget.value,
      enabled: _enabled,
      label: widget.label,
      onTap: _enabled ? () => _turn(!widget.value) : null,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _turn(!widget.value)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: _enabled ? (_) => _motion.to(_hold, 1) : null,
          onTapUp: _enabled ? (_) => _turn(!widget.value) : null,
          onTapCancel: _enabled ? () => _dragging ? null : _motion.to(_hold, 0) : null,
          onHorizontalDragStart: _enabled ? _start : null,
          onHorizontalDragUpdate: _enabled ? _update : null,
          onHorizontalDragEnd: _enabled ? _end : null,
          onHorizontalDragCancel: _enabled ? _letGo : null,
          child: RepaintBoundary(
            child: SizedBox(
              width: width,
              height: widget.size.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: FocusRing(
                      visible: _focused,
                      radius: _h / 2,
                      child: CustomPaint(
                        size: _track,
                        painter: _SwitchTrack(
                          read: () => _lead.value,
                          off: off,
                          on: widget.color,
                          rtl: _rtl,
                          shown: _enabled ? 1 : 0.5,
                          repaint: _motion,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: MeltSurface(repaint: _motion, frame: (size) => _frame(size, glass)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchTrack extends CustomPainter {
  _SwitchTrack({
    required this.read,
    required this.off,
    required this.on,
    required this.rtl,
    required this.shown,
    required super.repaint,
  });

  final double Function() read;
  final Color off;
  final Color on;
  final bool rtl;
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    final p = read().clamp(0.0, 1.0);
    final h = size.height;
    final round = Radius.circular(h / 2);
    Color dim(Color c, [double by = 1]) => c.withValues(alpha: c.a * shown * by);
    final gone = smooth(0.7, 1, p);
    if (gone < 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, round),
        Paint()..color = dim(off, 1 - gone),
      );
    }
    if (p <= 0.001) return;
    // The colour comes along behind the thumb.
    final length = h + (size.width - h) * p;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(rtl ? size.width - length : 0, 0, length, h), round),
      Paint()..color = dim(on, smooth(0, 0.35, p)),
    );
  }

  @override
  bool shouldRepaint(_SwitchTrack old) =>
      off != old.off || on != old.on || rtl != old.rtl || shown != old.shown;
}
