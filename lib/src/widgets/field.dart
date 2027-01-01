import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/surface.dart';
import 'common.dart';
import 'popover.dart' show panelGlass, panelInk;

/// One line to write in, with nothing around it.
///
/// It stands on `widgets.dart` alone, so it looks the same in every kind of app.
class MeltField extends StatefulWidget {
  /// Creates a field.
  const MeltField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.style,
    this.onSubmitted,
    this.onTapOutside,
  });

  /// Holds the text.
  final TextEditingController controller;

  /// Has the keyboard while it is written in.
  final FocusNode focusNode;

  /// Shown while it is empty.
  final String placeholder;

  /// How the text looks. Its colour is that of the cursor too.
  final TextStyle style;

  /// Called with the text when it is sent off.
  final ValueChanged<String>? onSubmitted;

  /// Called when something outside it is touched while it has the keyboard.
  final TapRegionCallback? onTapOutside;

  @override
  State<MeltField> createState() => _MeltFieldState();
}

class _MeltFieldState extends State<MeltField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final GlobalKey<EditableTextState> editableTextKey = GlobalKey<EditableTextState>();

  @override
  bool get forcePressEnabled => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  bool get selectionEnabled => true;

  late final _gestures = _Gestures(this);
  bool _handles = false;

  static bool get _touched => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(MeltField oldWidget) {
    super.didUpdateWidget(oldWidget);
    oldWidget.focusNode.removeListener(_changed);
    oldWidget.controller.removeListener(_changed);
    widget.focusNode.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_changed);
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  void _selected(TextSelection selection, SelectionChangedCause? cause) {
    final handles =
        _gestures.shouldShowSelectionToolbar &&
        _gestures.shouldShowSelectionHandles &&
        !selection.isCollapsed &&
        cause != SelectionChangedCause.keyboard;
    if (handles != _handles) setState(() => _handles = handles);
    if (cause == SelectionChangedCause.longPress) {
      editableTextKey.currentState?.bringIntoView(selection.extent);
    }
    if (!_touched && cause == SelectionChangedCause.drag) {
      editableTextKey.currentState?.hideToolbar();
    }
  }

  void _write() {
    final text = widget.controller;
    if (!text.selection.isValid) {
      text.selection = TextSelection.collapsed(offset: text.text.length);
    }
    editableTextKey.currentState?.requestKeyboard();
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.style.color!;
    final chosen = DefaultSelectionStyle.of(context).selectionColor ?? ink.withValues(alpha: 0.26);
    final strut = StrutStyle.fromTextStyle(widget.style, forceStrutHeight: true);
    final focus = widget.focusNode;

    return Semantics(
      enabled: true,
      onTap: _write,
      onFocus: () => focus.hasFocus ? _write() : focus.requestFocus(),
      onDidGainAccessibilityFocus: _touched ? null : focus.requestFocus,
      onDidLoseAccessibilityFocus: _touched ? null : focus.unfocus,
      child: TextFieldTapRegion(
        child: _gestures.buildGestureDetector(
          behavior: HitTestBehavior.translucent,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (widget.controller.text.isEmpty)
                Text(
                  widget.placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  strutStyle: strut,
                  style: widget.style.copyWith(color: ink.withValues(alpha: 0.62)),
                ),
              RepaintBoundary(
                child: EditableText(
                  key: editableTextKey,
                  controller: widget.controller,
                  focusNode: focus,
                  style: widget.style,
                  strutStyle: strut,
                  cursorColor: ink,
                  backgroundCursorColor: ink.withValues(alpha: 0.4),
                  cursorRadius: const Radius.circular(2),
                  cursorOpacityAnimates: true,
                  paintCursorAboveText: true,
                  selectionColor: focus.hasFocus ? chosen : null,
                  selectionControls: _touched ? _Handles(ink) : _noHandles,
                  showSelectionHandles: _handles,
                  rendererIgnoresPointer: true,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  keyboardAppearance: MeltTheme.brightnessOf(context),
                  magnifierConfiguration: _touched
                      ? _magnifier
                      : TextMagnifierConfiguration.disabled,
                  contextMenuBuilder: _menu,
                  onSelectionChanged: _selected,
                  onSubmitted: widget.onSubmitted,
                  onTapOutside: widget.onTapOutside,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // The same function with every build: another one would take the handles away.
  Widget _menu(BuildContext context, EditableTextState field) {
    if (SystemContextMenu.isSupportedByField(field)) {
      return SystemContextMenu.editableText(editableTextState: field);
    }
    return _Choices(
      items: field.contextMenuButtonItems,
      anchors: field.contextMenuAnchors,
      brightness: MeltTheme.brightnessOf(this.context),
    );
  }
}

/// The platform's own ways to put the cursor somewhere and to choose words.
class _Gestures extends TextSelectionGestureDetectorBuilder {
  _Gestures(this._field) : super(delegate: _field);

  final _MeltFieldState _field;

  @override
  void onDragSelectionEnd(TapDragEndDetails details) {
    _field.editableTextKey.currentState?.requestKeyboard();
    super.onDragSelectionEnd(details);
  }
}

final _noHandles = _Handles(null);

/// A line with a drop at its end, on each side of the chosen words.
class _Handles extends TextSelectionControls with TextSelectionHandleControls {
  _Handles(this.color);

  /// Without a colour there is nothing to see or hold, as with a mouse.
  final Color? color;

  static const _drop = 6.0;

  @override
  Size getHandleSize(double textLineHeight) =>
      color == null ? Size.zero : Size(_drop * 2, textLineHeight + _drop * 2 - 1.5);

  @override
  Offset getHandleAnchor(TextSelectionHandleType type, double textLineHeight) {
    final size = getHandleSize(textLineHeight);
    return switch (type) {
      _ when color == null => Offset.zero,
      TextSelectionHandleType.left => Offset(size.width / 2, size.height),
      _ => Offset(size.width / 2, textLineHeight),
    };
  }

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textLineHeight, [
    VoidCallback? onTap,
  ]) {
    if (color == null || type == TextSelectionHandleType.collapsed) return const SizedBox.shrink();
    return CustomPaint(
      size: getHandleSize(textLineHeight),
      painter: _HandlePainter(color!, above: type == TextSelectionHandleType.left),
    );
  }

  // Made anew with every build: the same colour is the same handles.
  @override
  bool operator ==(Object other) => other is _Handles && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter(this.color, {required this.above});

  final Color color;
  final bool above;

  @override
  void paint(Canvas canvas, Size size) {
    const r = _Handles._drop;
    final paint = Paint()..color = color;
    final drop = Offset(r, above ? r : size.height - r);
    final line = above
        ? Rect.fromLTRB(r - 1, r, r + 1, size.height)
        : Rect.fromLTRB(r - 1, 0, r + 1, size.height - r);
    canvas.drawPath(
      Path.combine(
        PathOperation.union,
        Path()..addRect(line),
        Path()..addOval(Rect.fromCircle(center: drop, radius: r)),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HandlePainter old) => color != old.color || above != old.above;
}

/// A lens over the finger while the cursor is moved.
final _magnifier = TextMagnifierConfiguration(
  shouldDisplayHandlesInMagnifier: false,
  magnifierBuilder: (context, controller, info) => _Lens(info),
);

class _Lens extends StatelessWidget {
  const _Lens(this.info);

  final ValueNotifier<MagnifierInfo> info;

  static const _size = Size(92, 46);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: info,
    builder: (context, info, _) {
      final line = info.currentLineBoundaries;
      final x = info.globalGesturePosition.dx.clamp(line.left, math.max(line.left, line.right));
      final top = math.max(info.caretRect.top - _size.height - 14, 0.0);
      return Positioned(
        left: x - _size.width / 2,
        top: top,
        child: RawMagnifier(
          size: _size,
          magnificationScale: 1.25,
          focalPointOffset: Offset(0, info.caretRect.center.dy - top - _size.height / 2),
          clipBehavior: Clip.hardEdge,
          decoration: const MagnifierDecoration(
            shape: StadiumBorder(side: BorderSide(color: Color(0x66FFFFFF))),
            shadows: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
        ),
      );
    },
  );
}

/// What can be done with the chosen words, on a drop of glass.
class _Choices extends StatelessWidget {
  const _Choices({required this.items, required this.anchors, required this.brightness});

  final List<ContextMenuButtonItem> items;
  final TextSelectionToolbarAnchors anchors;
  final Brightness brightness;

  static const _height = 44.0;

  static String? _name(BuildContext context, ContextMenuButtonItem item) {
    final words = WidgetsLocalizations.of(context);
    return item.label ??
        switch (item.type) {
          ContextMenuButtonType.cut => words.cutButtonLabel,
          ContextMenuButtonType.copy => words.copyButtonLabel,
          ContextMenuButtonType.paste => words.pasteButtonLabel,
          ContextMenuButtonType.selectAll => words.selectAllButtonLabel,
          ContextMenuButtonType.lookUp => words.lookUpButtonLabel,
          ContextMenuButtonType.searchWeb => words.searchWebButtonLabel,
          ContextMenuButtonType.share => words.shareButtonLabel,
          _ => null,
        };
  }

  @override
  Widget build(BuildContext context) {
    final named = [
      for (final item in items)
        if (_name(context, item) case final String name) (name, item.onPressed),
    ];
    if (named.isEmpty) return const SizedBox.shrink();
    final ink = panelInk(brightness);
    final safe = MediaQuery.paddingOf(context);
    final inset = Offset(8, safe.top + 8);

    return Padding(
      padding: EdgeInsets.fromLTRB(inset.dx, inset.dy, inset.dx, 8),
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: anchors.primaryAnchor - inset - const Offset(0, 18),
          anchorBelow:
              (anchors.secondaryAnchor ?? anchors.primaryAnchor) - inset + const Offset(0, 24),
        ),
        child: SizedBox(
          height: _height,
          child: Stack(
            children: [
              Positioned.fill(
                child: MeltSurface(
                  frame: (size) => MeltFrame(
                    body: Offset.zero & size,
                    radius: _height / 2,
                    material: panelGlass(brightness),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    for (final (name, press) in named)
                      Semantics(
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: press,
                          child: Container(
                            height: _height,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              name,
                              style: DefaultTextStyle.of(context).style.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                                letterSpacing: 0,
                                color: ink,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
