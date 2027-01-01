import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/touch.dart';
import 'common.dart';
import 'popover.dart';

/// One line of a [MeltMenu].
@immutable
class MeltMenuItem {
  /// Creates an item. Without [onPressed] it cannot be used.
  const MeltMenuItem({
    required this.label,
    required this.onPressed,
    this.icon,
    this.checked,
    this.destructive = false,
    this.startsGroup = false,
  });

  /// What it says.
  final String label;

  /// Called when it is chosen, after the menu has begun to close.
  final VoidCallback? onPressed;

  /// Its mark, on the leading side.
  final Widget? icon;

  /// For a choice: whether it is the one that is set. Null for an action.
  final bool? checked;

  /// Written in red, for what cannot be undone.
  final bool destructive;

  /// Draws a line between this and the one before.
  final bool startsGroup;
}

/// A list of things to do, on a [MeltPopover].
///
/// The finger can slide along the list: a drop of light stretches from line to line
/// after it, and letting go chooses. So do the arrow keys and Enter, and typing the
/// first letters finds a line.
///
/// ```dart
/// MeltMenu(
///   items: [
///     MeltMenuItem(label: 'Rename', onPressed: rename),
///     MeltMenuItem(label: 'Delete', destructive: true, onPressed: delete),
///   ],
///   builder: (context, menu) => MeltActionButton(...),
/// )
/// ```
class MeltMenu extends StatefulWidget {
  /// Creates a menu on the widget that [builder] makes.
  const MeltMenu({
    super.key,
    required this.builder,
    required this.items,
    this.controller,
    this.label,
    this.side = MeltPopoverSide.below,
    this.align = AlignmentDirectional.center,
    this.minWidth = 180,
    this.material,
    this.destructiveColor,
    this.haptics = true,
    this.onChanged,
  }) : assert(items.length > 0);

  /// Builds what the menu hangs on. Call the controller from it.
  final Widget Function(BuildContext context, MeltPopoverController menu) builder;

  /// Its lines.
  final List<MeltMenuItem> items;

  /// Opens and closes it from elsewhere.
  final MeltPopoverController? controller;

  /// What it is for, for screen readers.
  final String? label;

  /// Which side it opens on.
  final MeltPopoverSide side;

  /// Which of its sides lines up with the thing it hangs on.
  final AlignmentGeometry align;

  /// How narrow it may get.
  final double minWidth;

  /// Replaces the glass.
  final MeltMaterial? material;

  /// Colour of what cannot be undone. A red that is easy to read on the glass by
  /// default.
  final Color? destructiveColor;

  /// Whether moving from line to line is felt as well as seen.
  final bool haptics;

  /// Called with whether it is open when that changes.
  final ValueChanged<bool>? onChanged;

  @override
  State<MeltMenu> createState() => _MeltMenuState();
}

class _MeltMenuState extends State<MeltMenu> {
  @override
  Widget build(BuildContext context) => MeltPopover(
    controller: widget.controller,
    label: widget.label,
    side: widget.side,
    align: widget.align,
    material: widget.material,
    onChanged: widget.onChanged,
    builder: widget.builder,
    popover: (context, popover) => _MenuList(widget, popover),
  );
}

class _MenuList extends StatefulWidget {
  const _MenuList(this.menu, this.popover);

  final MeltMenu menu;
  final MeltPopoverController popover;

  @override
  State<_MenuList> createState() => _MenuListState();
}

class _MenuListState extends State<_MenuList> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltTouch _touch = MeltTouch(_motion);

  /// The drop of light: its ends move on their own, the one in front first.
  late final MeltSpring _top = _motion.spring(0, _ahead);
  late final MeltSpring _bottom = _motion.spring(0, _ahead);
  late final MeltSpring _shown = _motion.spring(0, Springs.light);

  static const _ahead = MeltSpringSpec(34, 0.8);
  static const _behind = MeltSpringSpec(20, 0.78);
  static const _pad = 7.0;
  static const _line = 9.0;

  final FocusNode _focus = FocusNode(debugLabel: 'MeltMenu');
  int? _at;
  String _typed = '';
  Duration _typedAt = Duration.zero;

  List<MeltMenuItem> get _items => widget.menu.items;

  double get _row => math.max(44, MediaQuery.textScalerOf(context).scale(16) * 1.35 + 20);

  double _startOf(int i) {
    var y = _pad + _row * i;
    for (var k = 1; k <= i; k++) {
      if (_items[k].startsGroup) y += _line;
    }
    return y;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(_MenuList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_at != null && _at! >= _items.length) _mark(null);
  }

  @override
  void dispose() {
    _focus.dispose();
    _motion.dispose();
    super.dispose();
  }

  int? _lineAt(Offset at) {
    for (var i = 0; i < _items.length; i++) {
      final y = _startOf(i);
      if (at.dy >= y && at.dy < y + _row) return _items[i].onPressed == null ? null : i;
    }
    return null;
  }

  void _mark(int? i, {bool felt = false}) {
    if (i == _at) return;
    final before = _at;
    setState(() => _at = i);
    if (i == null) {
      _motion.to(_shown, 0);
      return;
    }
    final y = _startOf(i);
    if (_shown.value < 0.05) {
      _motion
        ..jump(_top, y)
        ..jump(_bottom, y + _row);
    } else {
      final down = before == null || i > before;
      _motion
        ..to(_top, y, down ? _behind : _ahead)
        ..to(_bottom, y + _row, down ? _ahead : _behind);
    }
    _motion.to(_shown, 1);
    if (felt && widget.menu.haptics) unawaited(HapticFeedback.selectionClick());
  }

  void _choose(int? i) {
    if (i == null || !widget.popover.isOpen) return;
    final run = _items[i].onPressed;
    if (run == null) return;
    if (widget.menu.haptics) unawaited(HapticFeedback.lightImpact());
    widget.popover.close();
    run();
  }

  void _walk(int from, int by) {
    for (var i = from; i >= 0 && i < _items.length; i += by) {
      if (_items[i].onPressed == null) continue;
      _mark(i);
      final box = context.findRenderObject();
      box?.showOnScreen(
        rect: Rect.fromLTWH(0, _startOf(i), 1, _row),
        duration: const Duration(milliseconds: 120),
      );
      return;
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final n = _items.length;
    final typing =
        _typed.isNotEmpty && event.timeStamp - _typedAt < const Duration(milliseconds: 900);
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        _walk(_at == null ? 0 : _at! + 1, 1);
      case LogicalKeyboardKey.arrowUp:
        _walk(_at == null ? n - 1 : _at! - 1, -1);
      case LogicalKeyboardKey.home:
        _walk(0, 1);
      case LogicalKeyboardKey.end:
        _walk(n - 1, -1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        _choose(_at);
      // A space inside a name that is being typed belongs to it.
      case LogicalKeyboardKey.space when !typing:
        _choose(_at);
      default:
        final letter = event.character;
        if (letter == null || letter.isEmpty || event.logicalKey == LogicalKeyboardKey.tab) {
          return KeyEventResult.ignored;
        }
        // Letters typed in one go belong together.
        _typed = (typing ? _typed : '') + letter.toLowerCase();
        _typedAt = event.timeStamp;
        final found = _items.indexWhere(
          (i) => i.onPressed != null && i.label.toLowerCase().startsWith(_typed),
        );
        if (found >= 0) _walk(found, 1);
    }
    return KeyEventResult.handled;
  }

  Widget _lineOf(int i, Color ink) {
    final item = _items[i];
    final color = item.destructive
        ? widget.menu.destructiveColor ??
              (MeltTheme.brightnessOf(context) == Brightness.dark
                  ? const Color(0xFFFF7068)
                  : const Color(0xFFB81409))
        : ink;
    final icons = _items.any((i) => i.icon != null);
    final checks = _items.any((i) => i.checked != null);
    return Semantics(
      container: true,
      button: item.checked == null,
      inMutuallyExclusiveGroup: item.checked == null ? null : true,
      checked: item.checked,
      enabled: item.onPressed != null,
      label: item.label,
      onTap: item.onPressed == null ? null : () => _choose(i),
      excludeSemantics: true,
      child: Opacity(
        opacity: item.onPressed == null ? 0.4 : 1,
        child: SizedBox(
          height: _row,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 20),
            child: Row(
              children: [
                if (checks) ...[
                  SizedBox.square(
                    dimension: 18,
                    child: item.checked ?? false
                        ? CustomPaint(painter: _CheckPainter(color))
                        : null,
                  ),
                  const SizedBox(width: 10),
                ],
                if (icons) ...[
                  IconTheme.merge(
                    data: IconThemeData(color: color, size: 20),
                    child: SizedBox.square(dimension: 22, child: Center(child: item.icon)),
                  ),
                  const SizedBox(width: 12),
                ],
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color!;
    return Focus(
      autofocus: true,
      focusNode: _focus,
      onKeyEvent: _key,
      child: SingleChildScrollView(
        primary: false,
        child: MeltTouchArea(
          touch: _touch,
          onDown: () => _mark(_lineAt(_touch.from!)),
          onMove: (at, armed) => _mark(armed ? _lineAt(at) : null, felt: true),
          onHover: (at) => _mark(at == null ? null : _lineAt(at)),
          onTap: () => _choose(_at),
          onCancel: () => _mark(null),
          child: CustomPaint(
            painter: _LinePainter(this, ink, _motion),
            child: IntrinsicWidth(
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: widget.menu.minWidth),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: _pad),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < _items.length; i++) ...[
                        if (i > 0 && _items[i].startsGroup) const SizedBox(height: _line),
                        _lineOf(i, ink),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The drop of light behind the lines, and what parts the groups.
class _LinePainter extends CustomPainter {
  _LinePainter(this.state, this.ink, Listenable repaint) : super(repaint: repaint);

  final _MenuListState state;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 1; i < state._items.length; i++) {
      if (!state._items[i].startsGroup) continue;
      final y = state._startOf(i) - _MenuListState._line / 2;
      canvas.drawLine(
        Offset(16, y),
        Offset(size.width - 16, y),
        Paint()
          ..color = ink.withValues(alpha: 0.14)
          ..strokeWidth = 1,
      );
    }
    final shown = state._shown.value.clamp(0.0, 1.0);
    if (shown < 0.01) return;
    final top = math.min(state._top.value, state._bottom.value - 8);
    final bottom = state._bottom.value;
    // Stretched between two lines it gets thinner.
    final stretch = ((bottom - top) / state._row - 1).clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromLTRBR(
        7 + stretch * 7,
        top,
        size.width - 7 - stretch * 7,
        bottom,
        const Radius.circular(17),
      ),
      Paint()..color = ink.withValues(alpha: 0.13 * shown),
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide / 24;
    canvas.drawPath(
      Path()
        ..moveTo(5 * u, 12.8 * u)
        ..lineTo(10.3 * u, 18 * u)
        ..lineTo(19.4 * u, 6.4 * u),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.8 * u
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => color != old.color;
}
