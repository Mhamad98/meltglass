import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/surface.dart';
import 'common.dart';

/// Opens and closes a [MeltPopover] or a `MeltMenu`.
class MeltPopoverController extends ChangeNotifier {
  _MeltPopoverState? _state;

  /// Whether it is open.
  bool get isOpen => _state?._open ?? false;

  /// Lets the glass out.
  void open() => _state?._show();

  /// Draws it back in.
  void close() => _state?._hide();

  /// Opens it when it is closed, and closes it when it is open.
  void toggle() => isOpen ? close() : open();

  void _changed() => notifyListeners();
}

/// Which side of the thing it hangs on a popover opens on. Where there is no room
/// it takes the other side.
enum MeltPopoverSide {
  /// Under it.
  below,

  /// Over it.
  above,
}

/// A piece of glass that is let out by the thing it belongs to.
///
/// It leaves [builder]'s widget as a drop, runs out into a panel, and the neck
/// between the two snaps. Closed, it is drawn back to where it came from. A tap
/// outside, Escape and the back button close it.
///
/// It needs an [Overlay] above it, which every app with a `Navigator` has.
///
/// ```dart
/// MeltPopover(
///   popover: (context, popover) => const Padding(
///     padding: EdgeInsets.all(20),
///     child: Text('Seats are held for ten minutes.'),
///   ),
///   builder: (context, popover) => IconButton(
///     icon: const Icon(Icons.info),
///     onPressed: popover.toggle,
///   ),
/// )
/// ```
class MeltPopover extends StatefulWidget {
  /// Creates a popover on the widget that [builder] makes.
  const MeltPopover({
    super.key,
    required this.builder,
    required this.popover,
    this.controller,
    this.label,
    this.side = MeltPopoverSide.below,
    this.align = AlignmentDirectional.center,
    this.gap = 10,
    this.radius = 24,
    this.maxWidth = 360,
    this.material,
    this.onChanged,
  });

  /// Builds what the popover hangs on. Call the controller from it.
  final Widget Function(BuildContext context, MeltPopoverController popover) builder;

  /// Builds what is on the glass.
  final Widget Function(BuildContext context, MeltPopoverController popover) popover;

  /// Opens and closes it from elsewhere.
  final MeltPopoverController? controller;

  /// What it is, for screen readers.
  final String? label;

  /// Which side it opens on.
  final MeltPopoverSide side;

  /// Which of its sides lines up with the thing it hangs on. Only the horizontal
  /// part counts.
  final AlignmentGeometry align;

  /// How far away it comes to rest.
  final double gap;

  /// Its corner radius.
  final double radius;

  /// How wide it may get.
  final double maxWidth;

  /// Replaces the glass. By default it is clear and frosted.
  final MeltMaterial? material;

  /// Called with whether it is open when that changes.
  final ValueChanged<bool>? onChanged;

  @override
  State<MeltPopover> createState() => _MeltPopoverState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(EnumProperty('side', side));
  }
}

/// The glass of something that text is read on, lying above the page.
MeltMaterial panelGlass(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return MeltMaterial.clear(brightness).copyWith(
    tint: dark ? const Color(0x9E1A1B22) : const Color(0xB3FFFFFF),
    frost: 9,
    bend: 20,
    split: 0.1,
    rim: dark ? 0.5 : 0.8,
    sheen: 0.14,
    shade: 0.08,
    mirror: 0.16,
    shadow: dark ? 0.4 : 0.2,
    shadowDrop: 10,
    shadowSoftness: 22,
  );
}

/// What is written on [panelGlass].
Color panelInk(Brightness brightness) =>
    brightness == Brightness.dark ? const Color(0xFFF7F7F8) : const Color(0xFF14161A);

/// How wide the curved rim of a panel is: a panel is flat except near its edge.
MeltMaterial flatten(MeltMaterial material, Size size, double rim) =>
    material.copyWith(bevel: math.min(rim / math.max(size.shortestSide / 2, 1), material.bevel));

class _MeltPopoverState extends State<MeltPopover> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this)..addListener(_moved);

  /// Going there, growing tall and growing wide: each a little later than the last.
  late final MeltSpring _out = _motion.spring(0, _letOut);
  late final MeltSpring _wide = _motion.spring(0, _letOut);
  late final MeltSpring _tall = _motion.spring(0, _letOut);

  static const _letOut = MeltSpringSpec(17, 0.74);
  static const _drawIn = MeltSpringSpec(21);

  final OverlayPortalController _portal = OverlayPortalController();
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'MeltPopover');
  MeltPopoverController? _own;
  FocusNode? _before;
  bool _open = false;

  MeltPopoverController get _controller => widget.controller ?? (_own ??= MeltPopoverController());

  @override
  void initState() {
    super.initState();
    _controller._state = this;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(MeltPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.controller ?? _own;
    if (before != _controller) {
      before?._state = null;
      _controller._state = this;
    }
  }

  @override
  void dispose() {
    if (_controller._state == this) _controller._state = null;
    _own?.dispose();
    _scope.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _tell() {
    setState(() {});
    _controller._changed();
    widget.onChanged?.call(_open);
  }

  void _show() {
    if (_open) return;
    _open = true;
    _before = FocusManager.instance.primaryFocus;
    _portal.show();
    _motion
      ..to(_out, 1, _letOut)
      ..to(_tall, 1, const MeltSpringSpec(15, 0.78))
      ..to(_wide, 1, const MeltSpringSpec(13.5, 0.72));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _open && _scope.context != null) _scope.requestFocus();
    });
    _tell();
  }

  void _hide() {
    if (!_open) return;
    _open = false;
    _motion
      ..to(_wide, 0, _drawIn)
      ..to(_tall, 0, _drawIn)
      ..to(_out, 0, const MeltSpringSpec(18));
    // Back to where the keyboard was, unless it has gone elsewhere meanwhile.
    if (_scope.hasFocus && (_before?.context != null)) _before!.requestFocus();
    _before = null;
    _tell();
  }

  void _moved() {
    if (_open || !_portal.isShowing || _out.value > 0.02 && !_out.atRest) return;
    _portal.hide();
  }

  Widget _overlay(BuildContext context, OverlayChildLayoutInfo info) {
    final anchor = MatrixUtils.transformRect(
      info.childPaintTransform,
      Offset.zero & info.childSize,
    );
    final media = MediaQuery.of(context);
    final margin =
        EdgeInsets.fromLTRB(
          math.max(media.padding.left, media.viewInsets.left),
          math.max(media.padding.top, media.viewInsets.top),
          math.max(media.padding.right, media.viewInsets.right),
          math.max(media.padding.bottom, media.viewInsets.bottom),
        ) +
        const EdgeInsets.all(10);
    final place = PopoverPlace(
      anchor: anchor,
      room: margin.deflateRect(Offset.zero & info.overlaySize),
      side: widget.side,
      align: widget.align.resolve(Directionality.of(context)).x,
      gap: widget.gap,
      maxWidth: widget.maxWidth,
    );
    final brightness = MeltTheme.brightnessOf(context);
    final material = widget.material ?? panelGlass(brightness);

    Rect bodyIn(Size size) {
      final panel = place.rectOf(size);
      final from = place.seed(panel);
      final centre = Offset.lerp(from.center, panel.center, _out.value)!;
      return Rect.fromCenter(
        center: centre - panel.topLeft,
        width: math.max(mix(from.width, panel.width, _wide.value), 1),
        height: math.max(mix(from.height, panel.height, _tall.value), 1),
      );
    }

    MeltFrame frame(Size size) {
      final panel = place.rectOf(size);
      final body = bodyIn(size);
      final out = _out.value.clamp(0.0, 1.0);
      // What stays behind: it thins out, and with it the neck.
      final stay = (1 - smooth(0.25, 0.85, out)) * smooth(0, 0.08, out);
      final from = place.seed(panel);
      return MeltFrame(
        body: body,
        radius: math.min(widget.radius, body.shortestSide / 2),
        drops: [
          if (stay > 0.02)
            MeltDrop(from.center - panel.topLeft, Size(from.width * stay, from.height * stay)),
        ],
        melt: 30 * stay,
        material: flatten(material, body.size, 18),
        opacity: smooth(0, 0.12, _out.value),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: _open ? HitTestBehavior.opaque : HitTestBehavior.translucent,
              onTap: _open ? _hide : null,
            ),
          ),
        ),
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _PopoverLayout(place),
            child: IgnorePointer(
              ignoring: !_open,
              child: Semantics(
                container: true,
                scopesRoute: true,
                namesRoute: widget.label != null,
                explicitChildNodes: true,
                label: widget.label,
                onDismiss: _hide,
                child: FocusScope(
                  node: _scope,
                  onKeyEvent: (node, event) {
                    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
                      return KeyEventResult.ignored;
                    }
                    _hide();
                    return KeyEventResult.handled;
                  },
                  child: RepaintBoundary(
                    child: MeltSurface(
                      repaint: _motion,
                      frame: frame,
                      child: ClipPath(
                        clipper: _BodyClip(bodyIn, widget.radius, _motion),
                        child: ListenableBuilder(
                          listenable: _motion,
                          builder: (context, child) => Opacity(
                            opacity: smooth(0.35, 0.85, math.min(_tall.value, _wide.value)),
                            child: child,
                          ),
                          child: DefaultTextStyle(
                            style: DefaultTextStyle.of(context).style.copyWith(
                              color: panelInk(brightness),
                              fontSize: 16,
                              height: 1.35,
                              letterSpacing: 0,
                              decoration: TextDecoration.none,
                            ),
                            child: IconTheme.merge(
                              data: IconThemeData(color: panelInk(brightness), size: 20),
                              child: widget.popover(context, _controller),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_open,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _hide();
    },
    child: OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: _overlay,
      child: Builder(builder: (context) => widget.builder(context, _controller)),
    ),
  );
}

/// Where a panel goes, given where the thing it hangs on is.
@immutable
class PopoverPlace {
  /// Creates a place.
  const PopoverPlace({
    required this.anchor,
    required this.room,
    required this.side,
    required this.align,
    required this.gap,
    required this.maxWidth,
  });

  /// What it hangs on.
  final Rect anchor;

  /// Where it may be.
  final Rect room;

  /// Which side is wanted.
  final MeltPopoverSide side;

  /// -1 to line up the left sides, 1 for the right ones.
  final double align;

  /// How far from [anchor] it is.
  final double gap;

  /// How wide it may get.
  final double maxWidth;

  double get _over => anchor.top - gap - room.top;
  double get _under => room.bottom - anchor.bottom - gap;

  /// The most room there is on either side.
  Size get most => Size(math.min(maxWidth, room.width), math.max(math.max(_over, _under), 48));

  /// Where a panel of [size] goes.
  Rect rectOf(Size size) {
    final above = switch (side) {
      MeltPopoverSide.below => _under < size.height && _over > _under,
      MeltPopoverSide.above => _over >= size.height || _over >= _under,
    };
    final x = anchor.left + (anchor.width - size.width) * (align + 1) / 2;
    final y = above ? anchor.top - gap - size.height : anchor.bottom + gap;
    double within(double v, double low, double high) => math.max(math.min(v, high), low);
    return Offset(
          within(x, room.left, room.right - size.width),
          within(y, room.top, room.bottom - size.height),
        ) &
        size;
  }

  /// The drop that the panel starts as: on the side of [anchor] it leaves from.
  Rect seed(Rect panel) {
    final side = math.min(anchor.shortestSide * 0.72, 44.0);
    final above = panel.center.dy < anchor.center.dy;
    return Rect.fromCenter(
      center: Offset(anchor.center.dx, above ? anchor.top + side / 2 : anchor.bottom - side / 2),
      width: side,
      height: side,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PopoverPlace &&
      anchor == other.anchor &&
      room == other.room &&
      side == other.side &&
      align == other.align &&
      gap == other.gap &&
      maxWidth == other.maxWidth;

  @override
  int get hashCode => Object.hash(anchor, room, side, align, gap, maxWidth);
}

class _PopoverLayout extends SingleChildLayoutDelegate {
  const _PopoverLayout(this.place);

  final PopoverPlace place;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(place.most);

  @override
  Offset getPositionForChild(Size size, Size childSize) => place.rectOf(childSize).topLeft;

  @override
  bool shouldRelayout(_PopoverLayout old) => place != old.place;
}

class _BodyClip extends CustomClipper<Path> {
  _BodyClip(this.body, this.radius, Listenable reclip) : super(reclip: reclip);

  final Rect Function(Size size) body;
  final double radius;

  @override
  Path getClip(Size size) {
    final r = body(size);
    return Path()
      ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(radius, r.shortestSide / 2))));
  }

  @override
  bool shouldReclip(_BodyClip old) => true;
}
