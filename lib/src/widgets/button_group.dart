import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/surface.dart';
import '../engine/touch.dart';
import 'common.dart';

/// One button of a [MeltButtonGroup].
@immutable
class MeltGroupItem {
  /// Creates an item. Without [onPressed] it cannot be used.
  const MeltGroupItem({
    required this.label,
    required this.onPressed,
    this.id,
    this.icon,
    bool? showLabel,
    this.color,
  }) : showLabel = showLabel ?? icon == null,
       assert(showLabel != false || icon != null, 'An item needs an icon or a label to show.');

  /// What the button does: its text, and its accessible name.
  final String label;

  /// Called when it is pressed.
  final VoidCallback? onPressed;

  /// Tells the items apart when some come or go. Without it an item is known by
  /// its place in the list.
  final Object? id;

  /// Its mark.
  final Widget? icon;

  /// Whether the label is written out. By default only without an [icon].
  /// Changing it lets the button grow or shrink.
  final bool showLabel;

  /// Colours this button alone. Where it melts into the next one, the colours
  /// run into each other.
  final Color? color;
}

/// A few related actions, each a drop of the same glass.
///
/// Touch one and the others lean in and melt into it. The finger can slide on
/// along the group and press another one. An item that is added splits off from
/// its neighbour, and one that is taken away is drawn back in. With [together]
/// they all lie in one body.
///
/// ```dart
/// MeltButtonGroup(
///   label: 'Photo',
///   items: [
///     MeltGroupItem(label: 'Like', icon: const Icon(Icons.favorite), onPressed: like),
///     MeltGroupItem(label: 'Save', icon: const Icon(Icons.bookmark), onPressed: save),
///     MeltGroupItem(label: 'Share', onPressed: share, color: const Color(0xFF0A6CFF)),
///   ],
/// )
/// ```
class MeltButtonGroup extends StatefulWidget {
  /// Creates a group.
  const MeltButtonGroup({
    super.key,
    required this.items,
    this.label,
    this.axis = Axis.horizontal,
    this.size = MeltSize.md,
    this.together = false,
    this.color,
    this.foreground,
    this.material,
    this.haptics = true,
  }) : assert(items.length > 0 && items.length <= maxItems);

  /// The most items one group can hold.
  static const int maxItems = MeltFrame.maxDrops + 1;

  /// The buttons, at most [maxItems].
  final List<MeltGroupItem> items;

  /// What the group is for, for screen readers.
  final String? label;

  /// Side by side, or stacked.
  final Axis axis;

  /// Height of each button.
  final MeltSize size;

  /// Whether the buttons lie in one body instead of apart. Changing it melts
  /// them together or parts them.
  final bool together;

  /// Colours the glass. Without it the glass is clear.
  final Color? color;

  /// Colour of the labels and icons. Chosen for contrast by default.
  final Color? foreground;

  /// Replaces the glass itself. Wins over [color].
  final MeltMaterial? material;

  /// Whether presses are felt as well as seen.
  final bool haptics;

  @override
  State<MeltButtonGroup> createState() => _MeltButtonGroupState();
}

/// An item and everything about it that moves.
class _Piece {
  _Piece(this.id, this.item, MeltMotion motion, {required bool here})
    : width = motion.spring(0, Springs.fit),
      here = motion.spring(here ? 1 : 0, Springs.part),
      lead = motion.spring(0, const MeltSpringSpec(24)),
      near = motion.spring(0, Springs.part),
      open = motion.spring(item.showLabel ? 1 : 0, Springs.fit),
      shift = motion.spring(1, Springs.calm);

  final Object id;
  MeltGroupItem item;

  /// Its length with what it shows now.
  final MeltSpring width;

  /// 0 while it is still part of its neighbour, 1 once it is a drop of its own.
  final MeltSpring here;

  /// How much the finger's pull is on it.
  final MeltSpring lead;

  /// How much the others lean towards it.
  final MeltSpring near;

  /// How much of its label shows.
  final MeltSpring open;

  /// From its last colours to its present ones.
  final MeltSpring shift;

  _Look? was;
  late _Look look;
  bool leaving = false;
  bool focused = false;
  final FocusNode focus = FocusNode();

  List<MeltSpring> get springs => [width, here, lead, near, open, shift];

  bool get usable => !leaving && item.onPressed != null;

  _Look get now => was == null ? look : _Look.lerp(was!, look, shift.value.clamp(0.0, 1.0));
}

@immutable
class _Look {
  const _Look(this.tint, this.solid, this.ink);

  final Color tint;
  final Color solid;
  final Color ink;

  static _Look lerp(_Look a, _Look b, double t) => _Look(
    Color.lerp(a.tint, b.tint, t)!,
    Color.lerp(a.solid, b.solid, t)!,
    Color.lerp(a.ink, b.ink, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is _Look && tint == other.tint && solid == other.solid && ink == other.ink;

  @override
  int get hashCode => Object.hash(tint, solid, ink);
}

class _MeltButtonGroupState extends State<MeltButtonGroup> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this)..addListener(_sweepUp);
  late final MeltTouch _touch = MeltTouch(_motion);
  late final MeltSpring _together = _motion.spring(widget.together ? 1 : 0, Springs.join);

  List<_Piece> _pieces = [];
  _Piece? _held;
  _Piece? _tab;
  bool _sweeping = false;
  late MeltMaterial _base;

  double get _h => widget.size.height;
  bool get _vertical => widget.axis == Axis.vertical;
  bool get _rtl => !_vertical && Directionality.of(context) == TextDirection.rtl;

  TextStyle get _style => DefaultTextStyle.of(context).style.copyWith(
    fontSize: widget.size.fontSize,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
    decoration: TextDecoration.none,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(MeltButtonGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.together != oldWidget.together) {
      _motion.to(_together, widget.together ? 1 : 0, widget.together ? Springs.join : Springs.part);
    }
    _sync();
  }

  @override
  void dispose() {
    for (final p in _pieces) {
      p.focus.dispose();
    }
    _motion.dispose();
    super.dispose();
  }

  /// Brings the pieces in line with the widget's items.
  void _sync() {
    final brightness = MeltTheme.brightnessOf(context);
    _base =
        widget.material ??
        (widget.color == null
            ? MeltMaterial.clear(brightness)
            : MeltMaterial.tinted(widget.color!));
    final first = _pieces.isEmpty;
    final old = {for (final p in _pieces) p.id: p};
    final next = <_Piece>[];
    for (final (i, item) in widget.items.indexed) {
      final id = item.id ?? i;
      final known = old.remove(id);
      assert(known != null || next.every((p) => p.id != id), 'Two items share the id $id.');
      final piece = known ?? _Piece(id, item, _motion, here: first);
      piece.item = item;
      final look = _lookOf(item);
      final width = _widthOf(item);
      if (known == null) {
        piece.look = look;
        piece.width
          ..value = width
          ..target = width;
        if (!first) _motion.to(piece.here, 1, Springs.part);
      } else {
        if (width != piece.width.target) _motion.to(piece.width, width);
        final open = item.showLabel ? 1.0 : 0.0;
        if (open != piece.open.target) _motion.to(piece.open, open);
        if (look != piece.look) {
          piece
            ..was = piece.now
            ..look = look;
          _motion
            ..jump(piece.shift, 0)
            ..to(piece.shift, 1);
        }
        if (piece.leaving) {
          piece.leaving = false;
          _motion.to(piece.here, 1, Springs.part);
        }
      }
      next.add(piece);
    }
    // What is gone stays where it was until its neighbour has drawn it in.
    for (final gone in _pieces.where((p) => old.containsKey(p.id))) {
      final before = _pieces.indexOf(gone) - 1;
      final at = before < 0 ? 0 : next.indexOf(_pieces[before]) + 1;
      next.insert(at, gone);
      if (gone.leaving) continue;
      gone.leaving = true;
      if (_held == gone) _letGo();
      _motion
        ..to(gone.here, 0, const MeltSpringSpec(15))
        ..to(gone.near, 0);
    }
    for (final gone in next.where((p) => p.leaving).toList()) {
      if (gone.here.atRest || next.length > MeltButtonGroup.maxItems) {
        next.remove(gone);
        _discard(gone);
      }
    }
    _pieces = next;
    if (_held != null && !_held!.usable) _letGo();
    if (_tab == null || !_tab!.usable || !next.contains(_tab)) {
      _tab = next.where((p) => p.usable).firstOrNull;
    }
    for (final p in next) {
      p.focus
        ..canRequestFocus = p.usable
        ..skipTraversal = p != _tab;
    }
  }

  void _discard(_Piece piece) {
    piece.springs.forEach(_motion.forget);
    // Its widget lets go of it at the end of this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => piece.focus.dispose());
  }

  /// Takes away the pieces that have been drawn in.
  void _sweepUp() {
    if (_sweeping || !_pieces.any((p) => p.leaving && p.here.atRest)) return;
    _sweeping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sweeping = false;
      if (mounted) setState(_sync);
    });
  }

  _Look _lookOf(MeltGroupItem item) {
    final color = item.color;
    final own = color == null ? _base : MeltMaterial.tinted(color);
    final under = color ?? (widget.material == null ? widget.color : null) ?? own.solid;
    return _Look(own.tint, own.solid, widget.foreground ?? readableOn(under));
  }

  double _widthOf(MeltGroupItem item) {
    if (!item.showLabel) return _h;
    final text = measureLabel(context, item.label, _style);
    return item.icon == null ? _h * 1.1 + text : _h * (_textStart + 0.52) + text;
  }

  _GroupGeometry _geometry(Size size) => _GroupGeometry(
    size,
    _h,
    _pieces,
    together: _together.value,
    vertical: _vertical,
    rtl: _rtl,
    touch: _touch,
  );

  _Piece? _pieceAt(Offset at) {
    final rest = _geometry(laidOutSize(context)).rest;
    double away(Rect r) => _vertical
        ? (at.dy - r.center.dy).abs() - r.height / 2
        : (at.dx - r.center.dx).abs() - r.width / 2;
    var best = 0;
    for (var i = 1; i < rest.length; i++) {
      if (away(rest[i]) < away(rest[best])) best = i;
    }
    return _pieces[best].usable ? _pieces[best] : null;
  }

  void _lead(_Piece piece, double near, MeltSpringSpec spec) {
    for (final p in _pieces) {
      _motion
        ..to(p.lead, p == piece ? 1 : 0)
        ..to(p.near, p == piece ? near : 0, spec);
    }
  }

  void _letGo() {
    _held = null;
    for (final p in _pieces) {
      _motion.to(p.near, 0, Springs.part);
    }
  }

  void _down() {
    _touch.reach = 4 + _h * 0.12;
    final piece = _held = _pieceAt(_touch.from!);
    if (piece != null) _lead(piece, 1, Springs.calm);
  }

  void _move(Offset at, bool armed) {
    final piece = armed ? _pieceAt(at) : null;
    if (piece == null || piece == _held) {
      if (piece == null && _held != null) _letGo();
      return;
    }
    _held = piece;
    _touch.regrip(at);
    _lead(piece, 1, Springs.calm);
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
  }

  void _hover(Offset? at) {
    if (_touch.isHeld) return;
    final piece = at == null ? null : _pieceAt(at);
    if (piece != null) return _lead(piece, 0.35, Springs.calm);
    for (final p in _pieces) {
      _motion.to(p.near, 0);
    }
  }

  void _tap() {
    final piece = _held;
    _letGo();
    if (piece != null) _run(piece);
  }

  void _run(_Piece piece) {
    if (!piece.usable) return;
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
    piece.item.onPressed!();
  }

  void _focusOn(int from, int by) {
    final n = _pieces.length;
    for (var i = from; i >= 0 && i < n; i += by) {
      if (_pieces[i].usable) return _pieces[i].focus.requestFocus();
    }
  }

  void _walk(_Walk walk) {
    final at = _pieces.indexWhere((p) => p.focus.hasFocus);
    switch (walk) {
      case _Walk.next:
        _focusOn(at + 1, 1);
      case _Walk.previous:
        _focusOn(at - 1, -1);
      case _Walk.first:
        _focusOn(0, 1);
      case _Walk.last:
        _focusOn(_pieces.length - 1, -1);
    }
  }

  void _focusChanged(_Piece piece, bool on) {
    if (!on || !mounted) return;
    for (final p in _pieces) {
      p.focus.skipTraversal = p != piece;
    }
    _tab = piece;
  }

  MeltFrame _frame(Size size) {
    final g = _geometry(size);
    final looks = [for (final p in _pieces) p.now];
    final plain = looks.every((l) => l.tint == looks.first.tint);
    return MeltFrame(
      body: g.glass.first,
      radius: _vertical ? _h / 2 + 4 : _h,
      dropRadius: _vertical ? _h / 2 + 4 : double.infinity,
      drops: [
        for (var i = 1; i < g.glass.length; i++)
          MeltDrop(g.glass[i].center, g.glass[i].size, tint: plain ? null : looks[i].tint),
      ],
      melt: g.melt,
      material: _base.copyWith(tint: looks.first.tint, solid: looks.first.solid),
      press: _touch.light(_h),
    );
  }

  Widget _face(_Piece piece, Widget child, {bool label = false}) => ExcludeSemantics(
    child: ListenableBuilder(
      listenable: _motion,
      builder: (context, child) {
        final look = piece.now;
        final shown =
            smooth(0.45, 1, piece.here.value) * (label ? smooth(0.72, 1, piece.open.value) : 1);
        return Opacity(
          opacity: shown * (piece.item.onPressed == null ? 0.4 : 1),
          child: IconTheme.merge(
            data: IconThemeData(color: look.ink, size: _h * _iconSize),
            child: DefaultTextStyle(
              style: _style.copyWith(color: look.ink),
              child: child!,
            ),
          ),
        );
      },
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final next = _vertical
        ? LogicalKeyboardKey.arrowDown
        : (_rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight);
    final previous = _vertical
        ? LogicalKeyboardKey.arrowUp
        : (_rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft);
    final shortcuts = {
      SingleActivator(next): const _WalkIntent(_Walk.next),
      SingleActivator(previous): const _WalkIntent(_Walk.previous),
      const SingleActivator(LogicalKeyboardKey.home): const _WalkIntent(_Walk.first),
      const SingleActivator(LogicalKeyboardKey.end): const _WalkIntent(_Walk.last),
    };

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.label,
      child: MeltTouchArea(
        touch: _touch,
        enabled: _pieces.any((p) => p.usable),
        accepts: (at) => _pieceAt(at) != null,
        onDown: _down,
        onMove: _move,
        onHover: _hover,
        onTap: _tap,
        onCancel: _letGo,
        child: RepaintBoundary(
          child: CustomMultiChildLayout(
            delegate: _GroupLayout(
              pieces: _pieces,
              geometry: _geometry,
              together: _together,
              height: _h,
              vertical: _vertical,
              rtl: _rtl,
              relayout: _motion,
            ),
            children: [
              LayoutId(
                id: _Slot.glass,
                child: MeltSurface(frame: _frame, repaint: _motion),
              ),
              for (final p in _pieces) ...[
                if (p.item.icon case final icon?)
                  LayoutId(
                    id: (p, _Slot.icon),
                    child: _face(p, FittedBox(child: icon)),
                  ),
                LayoutId(
                  id: (p, _Slot.label),
                  child: _face(p, ControlLabel(p.item.label), label: true),
                ),
                LayoutId(
                  id: (p, _Slot.button),
                  child: Semantics(
                    key: ObjectKey(p),
                    container: true,
                    button: true,
                    enabled: p.usable,
                    label: p.item.label,
                    onTap: p.usable ? () => _run(p) : null,
                    child: FocusableActionDetector(
                      enabled: p.usable,
                      focusNode: p.focus,
                      mouseCursor: p.usable ? SystemMouseCursors.click : SystemMouseCursors.basic,
                      shortcuts: shortcuts,
                      onFocusChange: (on) => _focusChanged(p, on),
                      onShowFocusHighlight: (on) => setState(() => p.focused = on),
                      actions: {
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            _motion.kick(p.near, 9);
                            _run(p);
                            return null;
                          },
                        ),
                        _WalkIntent: CallbackAction<_WalkIntent>(
                          onInvoke: (i) {
                            _walk(i.walk);
                            return null;
                          },
                        ),
                      },
                      child: FocusRing(
                        visible: p.focused,
                        radius: _h / 2,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('pieces', _pieces.length));
  }
}

enum _Walk { next, previous, first, last }

class _WalkIntent extends Intent {
  const _WalkIntent(this.walk);

  final _Walk walk;
}

// Shares of the height.
const _iconSize = 0.42;
const _iconStart = 0.36;
const _textStart = 0.94;
const _gap = 0.17;

/// Where every piece is on this frame.
class _GroupGeometry {
  _GroupGeometry(
    Size size,
    double h,
    List<_Piece> pieces, {
    required double together,
    required bool vertical,
    required bool rtl,
    required MeltTouch touch,
  }) {
    final n = pieces.length;
    final t = together.clamp(0.0, 1.0);
    final here = [for (final p in pieces) math.max(p.here.value, 0.0)];
    final natural = naturalSize(h, pieces, together, vertical);

    // Given too little room, the ones with a label get shorter.
    var long = [for (final p in pieces) vertical ? h : p.width.value];
    final missing = vertical ? 0.0 : natural.width - size.width;
    if (missing > 0.5) {
      final spare = [for (final w in long) math.max(w - h, 0.0)];
      final all = spare.fold(0.0, (a, b) => a + b);
      final keep = all <= 0 ? 1.0 : math.max(1 - missing / all, 0.0);
      long = [for (var i = 0; i < n; i++) long[i] - spare[i] * (1 - keep)];
    }

    // At rest, along the group.
    final start = <double>[];
    final gaps = <double>[];
    var at = 0.0;
    for (var i = 0; i < n; i++) {
      final gap = i == 0 ? 0.0 : gapBetween(h, here[i - 1], here[i], together);
      at += gap;
      gaps.add(gap);
      start.add(at);
      at += long[i] * here[i];
    }

    // The gaps close around the one that is held, the nearest the most, and the
    // held one itself stays under the finger.
    final moved = <double>[];
    var back = 0.0;
    for (var k = 0; k < n; k++) {
      var close = 0.0;
      for (var i = 0; i < n; i++) {
        close += pieces[i].near.value * 0.78 * math.pow(0.5, k > i ? k - i - 1 : i - k);
      }
      back += gaps[k] * close.clamp(-0.25, 0.92);
      moved.add(-back);
    }
    var weight = 1e-9;
    var hold = 0.0;
    for (var i = 0; i < n; i++) {
      final w = pieces[i].near.value.abs();
      weight += w;
      hold += w * moved[i];
    }
    hold /= weight;

    final cross = vertical ? size.width : h;
    Rect place(double from, double length, double breadth) {
      final side = (cross - breadth) / 2;
      if (vertical) return Rect.fromLTWH(side, from, breadth, length);
      return Rect.fromLTWH(rtl ? size.width - from - length : from, side, length, breadth);
    }

    // In one body, neighbours reach into each other by a whole round end, so that
    // their edges make one straight line.
    final reach = h / 2 * t;
    var bud = 0.0;
    var held = 0.0;
    for (var i = 0; i < n; i++) {
      final p = pieces[i];
      final length = long[i] * here[i];
      final breadth = vertical
          ? mix(math.min(length, cross), cross, here[i].clamp(0.0, 1.0))
          : math.min(h, length);
      final from = start[i] + moved[i] - hold;
      rest.add(place(start[i], length, cross));

      // Whoever is held is drawn along by the finger, the others hang on it.
      var hangs = 0.0;
      for (var j = 0; j < n; j++) {
        hangs += pieces[j].lead.value * math.pow(0.55, (i - j).abs());
      }
      final own = mix(p.lead.value.clamp(0.0, 1.0), 1, t);
      final by = touch.pull * own + touch.trail * (hangs.clamp(0.0, 1.0) - own).clamp(0.0, 1.0);
      final before = i == 0 ? 0.0 : reach * here[i].clamp(0.0, 1.0);
      final after = i == n - 1 ? 0.0 : reach * here[i].clamp(0.0, 1.0);
      glass.add(
        touch.shape(place(from - before, length + before + after, breadth), by: by, share: own),
      );
      faces.add(place(from, length, cross).shift(by));
      if (n > 1) bud = math.max(bud, math.sin(here[i].clamp(0.0, 1.0) * math.pi));
      held += p.near.value;
    }

    // Soft enough for the closed gaps to fill, too little for an open one. Once
    // the pieces lie in each other, a soft union would only swell them.
    final joining = smooth(0, 0.12, t) * (1 - smooth(0.3, 0.9, t));
    final apart = 1 - smooth(0, 0.4, t);
    melt = h * 0.32 * math.max(joining, math.max(bud * (1 - t), held.clamp(0.0, 1.0) * apart));
  }

  static double gapBetween(double h, double a, double b, double together) =>
      h * _gap * math.min(a, b).clamp(0.0, 1.0) * (1 - together).clamp(0.0, 1.3);

  static Size naturalSize(double h, List<_Piece> pieces, double together, bool vertical) {
    var along = 0.0;
    var across = 0.0;
    for (final (i, p) in pieces.indexed) {
      final here = math.max(p.here.value, 0.0);
      if (i > 0) along += gapBetween(h, math.max(pieces[i - 1].here.value, 0), here, together);
      along += (vertical ? h : p.width.value) * here;
      across = math.max(across, mix(h, p.width.value, here.clamp(0.0, 1.0)));
    }
    return vertical ? Size(across, along) : Size(along, h);
  }

  /// Where each one is when nothing holds it.
  final List<Rect> rest = [];

  /// Its glass.
  final List<Rect> glass = [];

  /// Where its icon and label go.
  final List<Rect> faces = [];

  late final double melt;
}

enum _Slot { glass, icon, label, button }

class _GroupLayout extends MultiChildLayoutDelegate {
  _GroupLayout({
    required this.pieces,
    required this.geometry,
    required this.together,
    required this.height,
    required this.vertical,
    required this.rtl,
    required super.relayout,
  });

  final List<_Piece> pieces;
  final _GroupGeometry Function(Size size) geometry;
  final MeltSpring together;
  final double height;
  final bool vertical;
  final bool rtl;

  @override
  Size getSize(BoxConstraints constraints) =>
      constraints.constrain(_GroupGeometry.naturalSize(height, pieces, together.value, vertical));

  @override
  void performLayout(Size size) {
    layoutChild(_Slot.glass, BoxConstraints.tight(size));
    positionChild(_Slot.glass, Offset.zero);
    final h = height;
    final g = geometry(size);
    for (final (i, p) in pieces.indexed) {
      final face = g.faces[i];
      final open = p.open.value.clamp(0.0, 1.0);
      final hasIcon = hasChild((p, _Slot.icon));
      double x(double start, double width) => rtl ? face.right - start - width : face.left + start;
      if (hasIcon) {
        final side = h * _iconSize;
        layoutChild((p, _Slot.icon), BoxConstraints.tight(Size.square(side)));
        final start = mix(math.min(face.width, h) / 2 - side / 2, h * _iconStart, open);
        positionChild((p, _Slot.icon), Offset(x(start, side), face.center.dy - side / 2));
      }
      final start = h * (hasIcon ? _textStart : 0.55);
      final short =
          size.width < _GroupGeometry.naturalSize(h, pieces, together.value, vertical).width - 0.5;
      final text = layoutChild(
        (p, _Slot.label),
        BoxConstraints(
          maxWidth: short ? math.max(face.width - start - h * 0.45, 0) : double.infinity,
        ),
      );
      positionChild((
        p,
        _Slot.label,
      ), Offset(x(start, text.width), face.center.dy - text.height / 2));
      layoutChild((p, _Slot.button), BoxConstraints.tight(g.rest[i].size));
      positionChild((p, _Slot.button), g.rest[i].topLeft);
    }
  }

  @override
  bool shouldRelayout(_GroupLayout old) => true;
}
