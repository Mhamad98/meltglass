import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/surface.dart';
import '../engine/touch.dart';
import 'common.dart';

/// A search that waits as a drop and runs out into a field.
///
/// Touched, the drop stretches over the width it is given. With the first letter a
/// second drop splits off its end, which clears the field and melts back in.
/// Left empty, it gathers into a drop again.
///
/// ```dart
/// MeltSearch(
///   label: 'Search',
///   placeholder: 'Songs, people, places',
///   onChanged: (text) => setState(() => query = text),
/// )
/// ```
class MeltSearch extends StatefulWidget {
  /// Creates a search.
  const MeltSearch({
    super.key,
    required this.label,
    this.placeholder,
    this.clearLabel = 'Clear',
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.stretches = true,
    this.width,
    this.size = MeltSize.md,
    this.color,
    this.foreground,
    this.material,
    this.haptics = true,
  });

  /// What it is, for screen readers.
  final String label;

  /// Shown in the field while it is empty. [label] by default.
  final String? placeholder;

  /// What the drop that clears the field is called, for screen readers.
  final String clearLabel;

  /// Holds the text.
  final TextEditingController? controller;

  /// Focuses the field, and with it opens the search.
  final FocusNode? focusNode;

  /// Called with every change of the text, also when it is cleared.
  final ValueChanged<String>? onChanged;

  /// Called when the search key is pressed.
  final ValueChanged<String>? onSubmitted;

  /// Whether it is a drop while it is empty and not in use. Otherwise it always is
  /// a field.
  final bool stretches;

  /// How wide the open field is. By default as wide as it may be.
  final double? width;

  /// Height of the field.
  final MeltSize size;

  /// Colours the glass. Without it the glass is clear.
  final Color? color;

  /// Colour of the text and the marks. Chosen for contrast by default.
  final Color? foreground;

  /// Replaces the glass itself. Wins over [color].
  final MeltMaterial? material;

  /// Whether opening it is felt as well as seen.
  final bool haptics;

  @override
  State<MeltSearch> createState() => _MeltSearchState();
}

class _MeltSearchState extends State<MeltSearch> with SingleTickerProviderStateMixin {
  static const _gap = 0.16;

  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltTouch _touch = MeltTouch(_motion, reach: 9);
  late final MeltSpring _open = _motion.spring(_wantsOpen ? 1 : 0, Springs.fit);
  late final MeltSpring _split = _motion.spring(_hasText ? 1 : 0, Springs.part);

  TextEditingController? _ownText;
  FocusNode? _ownFocus;
  bool _focused = false;
  bool _pressedClear = false;
  String _told = '';

  TextEditingController get _text => widget.controller ?? (_ownText ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode(debugLabel: 'MeltSearch'));

  bool get _hasText => _text.text.isNotEmpty;
  bool get _wantsOpen => !widget.stretches || _hasText || _focus.hasFocus || _opening;
  bool _opening = false;

  double get _h => widget.size.height;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  @override
  void initState() {
    super.initState();
    _told = _text.text;
    _text.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(MeltSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownText)?.removeListener(_changed);
      _text.addListener(_changed);
      _told = _text.text;
    }
    if (widget.focusNode != oldWidget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
    _settle();
  }

  @override
  void dispose() {
    _text.removeListener(_changed);
    _focus.removeListener(_changed);
    _ownText?.dispose();
    _ownFocus?.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _settle() {
    final open = _wantsOpen ? 1.0 : 0.0;
    if (open != _open.target) _motion.to(_open, open);
    final split = _hasText ? 1.0 : 0.0;
    if (split != _split.target) {
      _motion.to(_split, split, _hasText ? Springs.part : Springs.join);
    }
  }

  void _changed() {
    if (_focus.hasFocus) _opening = false;
    setState(() {});
    _settle();
    if (_text.text == _told) return;
    _told = _text.text;
    widget.onChanged?.call(_told);
  }

  void _enter() {
    if (_wantsOpen) return _focus.requestFocus();
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    setState(() => _opening = true);
    _settle();
    // The field takes the keyboard as soon as it is there to take it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _clear() {
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    _text.clear();
    _focus.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (!_hasText && !_focus.hasFocus) return KeyEventResult.ignored;
    _text.clear();
    _focus.unfocus();
    return KeyEventResult.handled;
  }

  /// From the leading side, turned around for a right-to-left page.
  Rect _place(double start, double end, Size size) => _rtl
      ? Rect.fromLTRB(size.width - end, 0, size.width - start, _h)
      : Rect.fromLTRB(start, 0, end, _h);

  Rect _field(Size size) =>
      _place(0, math.max(size.width - _h * (1 + _gap) * _split.value, _h), size);
  Rect _drop(Size size) => _place(size.width - _h, size.width, size);

  bool _onClear(Offset at) {
    final size = laidOutSize(context);
    return _hasText && _drop(size).inflate(4).contains(at);
  }

  MeltFrame _frame(Size size, MeltMaterial material) {
    final split = _split.value;
    final s = split.clamp(0.0, 1.0);
    final clear = _pressedClear;
    final drop = _drop(size);
    final grown = drop.deflate(_h * 0.2 * (1 - s));
    final body = _field(size);
    return MeltFrame(
      body: clear ? body : _touch.shape(body, by: _touch.pull * (1 - 0.7 * _open.value)),
      radius: _h,
      drops: [
        if (split > 0.01)
          MeltDrop(
            clear ? _touch.shape(grown).center : grown.center,
            clear ? _touch.shape(grown).size : grown.size,
          ),
      ],
      melt: _h * 0.36 * math.sin(s * math.pi),
      material: material,
      press: _touch.light(_h),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = MeltTheme.brightnessOf(context);
    final material =
        widget.material ??
        (widget.color == null
            ? MeltMaterial.clear(brightness).copyWith(frost: 4)
            : MeltMaterial.tinted(widget.color!));
    final ink =
        widget.foreground ??
        (widget.color != null
            ? readableOn(widget.color!)
            : (brightness == Brightness.dark ? const Color(0xFFF7F7F8) : const Color(0xFF14161A)));
    final open = _wantsOpen;
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: widget.size.fontSize,
      fontWeight: FontWeight.w500,
      height: 1.25,
      letterSpacing: 0,
      color: ink,
      decoration: TextDecoration.none,
    );

    // Where its width is given, such as in a row, it is still a drop in that room.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: FocusRing(
          visible: _focused && !open,
          radius: _h / 2,
          child: MeltTouchArea(
            touch: _touch,
            onDown: () => _pressedClear = _onClear(_touch.from!),
            onTap: () => _pressedClear ? _clear() : _enter(),
            child: RepaintBoundary(
              child: CustomMultiChildLayout(
                delegate: _SearchLayout(this, widget.width, _motion),
                children: [
                  LayoutId(
                    id: _Part.glass,
                    child: MeltSurface(repaint: _motion, frame: (size) => _frame(size, material)),
                  ),
                  LayoutId(
                    id: _Part.field,
                    child: IgnorePointer(
                      ignoring: !open,
                      child: ExcludeSemantics(
                        excluding: !open,
                        child: ListenableBuilder(
                          listenable: _motion,
                          builder: (context, child) =>
                              Opacity(opacity: smooth(0.35, 0.9, _open.value), child: child),
                          child: Semantics(
                            container: true,
                            label: widget.label,
                            child: CupertinoTextField.borderless(
                              controller: _text,
                              focusNode: _focus,
                              placeholder: widget.placeholder ?? widget.label,
                              placeholderStyle: style.copyWith(color: ink.withValues(alpha: 0.62)),
                              style: style,
                              cursorColor: ink,
                              padding: EdgeInsets.zero,
                              maxLines: 1,
                              textInputAction: TextInputAction.search,
                              autocorrect: false,
                              onSubmitted: widget.onSubmitted,
                              // Otherwise a tap on the glass around it would take the keyboard away.
                              onTapOutside: (e) {
                                final box = this.context.findRenderObject()! as RenderBox;
                                final at = box.globalToLocal(e.position);
                                if (!(Offset.zero & box.size).contains(at)) _focus.unfocus();
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  LayoutId(
                    id: _Part.loupe,
                    child: Semantics(
                      container: true,
                      button: open ? null : true,
                      label: open ? null : widget.label,
                      onTap: open ? null : _enter,
                      child: FocusableActionDetector(
                        enabled: !open,
                        onShowFocusHighlight: (on) => setState(() => _focused = on),
                        mouseCursor: SystemMouseCursors.click,
                        actions: {
                          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _enter()),
                        },
                        child: CustomPaint(
                          painter: _MarkPainter(ink, read: () => 1, loupe: true, repaint: _motion),
                        ),
                      ),
                    ),
                  ),
                  LayoutId(
                    id: _Part.clear,
                    child: Semantics(
                      container: _hasText,
                      button: _hasText ? true : null,
                      label: _hasText ? widget.clearLabel : null,
                      onTap: _hasText ? _clear : null,
                      child: CustomPaint(
                        painter: _MarkPainter(
                          ink,
                          read: () => smooth(0.4, 0.95, _split.value),
                          loupe: false,
                          repaint: _motion,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(FlagProperty('open', value: _wantsOpen, ifTrue: 'open', ifFalse: 'a drop'));
  }
}

enum _Part { glass, field, loupe, clear }

class _SearchLayout extends MultiChildLayoutDelegate {
  _SearchLayout(this.state, this.width, Listenable relayout) : super(relayout: relayout);

  final _MeltSearchState state;
  final double? width;

  @override
  Size getSize(BoxConstraints constraints) {
    final widest = constraints.hasBoundedWidth ? constraints.maxWidth : 280.0;
    final full = math.min(width ?? widest, widest);
    return constraints.constrain(
      Size(math.max(mix(state._h, full, state._open.value), state._h), state._h),
    );
  }

  @override
  void performLayout(Size size) {
    final h = state._h;
    final rtl = state._rtl;
    layoutChild(_Part.glass, BoxConstraints.tight(size));
    positionChild(_Part.glass, Offset.zero);

    layoutChild(_Part.loupe, BoxConstraints.tight(Size.square(h)));
    positionChild(_Part.loupe, Offset(rtl ? size.width - h : 0, 0));

    final drop = state._drop(size);
    layoutChild(_Part.clear, BoxConstraints.tight(drop.size));
    positionChild(_Part.clear, drop.topLeft);

    final field = state._field(size);
    final wide = math.max(field.width - h * 1.36, 0.0);
    final box = layoutChild(
      _Part.field,
      BoxConstraints(minWidth: wide, maxWidth: wide, maxHeight: h),
    );
    positionChild(
      _Part.field,
      Offset(rtl ? field.right - h * 0.9 - wide : field.left + h * 0.9, (h - box.height) / 2),
    );
  }

  @override
  bool shouldRelayout(_SearchLayout old) => true;
}

/// A loupe, or a cross.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, {required this.read, required this.loupe, required super.repaint});

  final Color color;
  final double Function() read;
  final bool loupe;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = read();
    if (shown <= 0.01) return;
    final u = size.shortestSide / 48;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.3 * u
      ..color = color.withValues(alpha: color.a * shown);
    final c = size.center(Offset.zero);
    if (loupe) {
      canvas
        ..drawCircle(c + Offset(-1.8, -1.8) * u, 6.6 * u, pen)
        ..drawLine(c + Offset(3.1, 3.1) * u, c + Offset(8, 8) * u, pen);
    } else {
      final r = 5.6 * u * mix(0.5, 1, shown);
      canvas
        ..drawLine(c + Offset(-r, -r), c + Offset(r, r), pen)
        ..drawLine(c + Offset(r, -r), c + Offset(-r, r), pen);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => color != old.color || loupe != old.loupe;
}
