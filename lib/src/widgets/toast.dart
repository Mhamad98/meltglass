import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../engine/material.dart';
import '../engine/motion.dart';
import '../engine/surface.dart';
import 'common.dart';
import 'popover.dart' show flatten, panelGlass, panelInk;
import 'text.dart';

/// Which edge of the screen toasts drop from.
enum MeltToastFrom {
  /// The top.
  top,

  /// The bottom.
  bottom,
}

/// Something that can be done from a toast.
@immutable
class MeltToastAction {
  /// Creates an action. The toast leaves when it is pressed.
  const MeltToastAction(this.label, this.onPressed);

  /// What it says.
  final String label;

  /// Called when it is pressed.
  final VoidCallback onPressed;
}

/// A few words that drop in from the edge of the screen.
///
/// A toast hangs on the edge by a neck until it is heavy enough to fall. The next
/// one pushes it along, they melt together as they pass, and a toast that leaves is
/// drawn back to where it came from, or into its neighbour. A finger can flick it
/// away, and as long as it is touched it stays.
///
/// ```dart
/// MeltToast.show(context, 'Link copied');
///
/// final toast = MeltToast.show(context, 'Uploading', duration: null);
/// await upload();
/// toast.update('Uploaded', duration: const Duration(seconds: 3));
/// ```
abstract final class MeltToast {
  /// The most toasts on one edge. The oldest makes room.
  static const int most = 3;

  static final Expando<Map<MeltToastFrom, _Deck>> _decks = Expando();

  /// Shows [message] on the nearest root [Overlay], which every app with a
  /// `Navigator` has.
  ///
  /// It leaves after [duration], or with null stays until it is closed. [color]
  /// colours the glass, and [icon] goes before the words.
  static MeltToastHandle show(
    BuildContext context,
    String message, {
    Widget? icon,
    Color? color,
    MeltToastAction? action,
    Duration? duration = const Duration(seconds: 4),
    MeltToastFrom from = MeltToastFrom.top,
    bool haptics = true,
  }) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final decks = _decks[overlay] ??= {};
    final deck = decks[from] ??= _Deck(from);
    deck
      ..direction = Directionality.of(context)
      ..brightness = MeltTheme.brightnessOf(context)
      ..style = _styleAt(context);
    final toast = _Toast(message, icon, color, action, duration);
    deck.toasts.insert(0, toast);
    final standing = deck.toasts.where((t) => !t.leaving).toList();
    for (final old in standing.skip(most)) {
      old.leaving = true;
    }
    if (haptics) unawaited(HapticFeedback.lightImpact());
    if (deck.entry == null) {
      final entry = deck.entry = OverlayEntry(builder: (context) => _DeckView(deck));
      overlay.insert(entry);
    } else {
      deck.changed();
    }
    return MeltToastHandle._(deck, toast);
  }
}

/// The app's own text style, also above a `Scaffold`, where the default one is there
/// only to show that something is missing. Then the page below [context] knows it.
TextStyle _styleAt(BuildContext context) {
  final style = DefaultTextStyle.of(context).style;
  if (!_isMissing(style)) return style;
  TextStyle? found;
  void look(Element element) {
    if (found != null) return;
    if (element.widget case DefaultTextStyle(:final style) when !_isMissing(style)) {
      found = style;
    } else {
      element.visitChildElements(look);
    }
  }

  context.visitChildElements(look);
  return found ?? const TextStyle();
}

bool _isMissing(TextStyle style) =>
    style.fontFamily == 'monospace' && style.decoration == TextDecoration.underline;

/// A toast that has been shown.
class MeltToastHandle {
  MeltToastHandle._(this._deck, this._toast);

  final _Deck _deck;
  final _Toast _toast;

  /// Whether it is still there.
  bool get isOpen => !_toast.leaving;

  /// Completes when it begins to leave.
  Future<void> get closed => _toast.closed.future;

  /// Gives it something else to say. The words melt into the new ones, and it
  /// leaves [duration] from now.
  void update(
    String message, {
    Widget? icon,
    Color? color,
    MeltToastAction? action,
    Duration? duration = const Duration(seconds: 4),
  }) {
    if (!isOpen) return;
    _toast
      ..message = message
      ..icon = icon
      ..color = color
      ..action = action
      ..duration = duration
      ..fresh = true;
    _deck.changed();
  }

  /// Lets it go.
  void close() => _deck.dismiss(_toast);
}

class _Toast {
  _Toast(this.message, this.icon, this.color, this.action, this.duration);

  String message;
  Widget? icon;
  Color? color;
  MeltToastAction? action;
  Duration? duration;

  /// Its time has to start over.
  bool fresh = true;
  bool leaving = false;
  bool held = false;

  /// How far the finger has gone.
  double drawn = 0;
  Timer? timer;
  final Completer<void> closed = Completer();

  /// Made when it is first on the screen.
  _Moves? moves;
}

class _Moves {
  _Moves(this.motion, Size size, double at)
    : here = motion.spring(0, _fall),
      y = motion.spring(at, Springs.fit),
      wide = motion.spring(size.width, Springs.fit),
      tall = motion.spring(size.height, Springs.fit),
      pull = motion.spring(0, Springs.home);

  static const _fall = MeltSpringSpec(12.5, 0.66);

  final MeltMotion motion;

  /// 0 while it is part of the edge, 1 once it has come to rest.
  final MeltSpring here;

  /// Its middle, from the edge.
  final MeltSpring y;
  final MeltSpring wide;
  final MeltSpring tall;

  /// How far a finger has drawn it, away from the edge.
  final MeltSpring pull;

  void forget() => [here, y, wide, tall, pull].forEach(motion.forget);
}

/// The toasts on one edge of one overlay, the newest first.
class _Deck extends ChangeNotifier {
  _Deck(this.from);

  final MeltToastFrom from;
  final List<_Toast> toasts = [];
  OverlayEntry? entry;
  TextDirection direction = TextDirection.ltr;
  Brightness brightness = Brightness.light;
  TextStyle style = const TextStyle();

  void changed() => notifyListeners();

  void dismiss(_Toast toast) {
    if (toast.leaving) return;
    toast.leaving = true;
    changed();
  }

  /// Gone for good.
  void drop(_Toast toast) {
    toast.timer?.cancel();
    toasts.remove(toast);
    if (toasts.isNotEmpty) return;
    entry
      ?..remove()
      ..dispose();
    entry = null;
  }
}

class _DeckView extends StatefulWidget {
  const _DeckView(this.deck);

  final _Deck deck;

  @override
  State<_DeckView> createState() => _DeckViewState();
}

class _DeckViewState extends State<_DeckView> with SingleTickerProviderStateMixin {
  static const _space = 9.0;
  static const _side = 20.0;

  late final MeltMotion _motion = MeltMotion(vsync: this)..addListener(_sweepUp);
  bool _sweeping = false;

  _Deck get _deck => widget.deck;
  bool get _top => _deck.from == MeltToastFrom.top;

  TextStyle get _style => _deck.style.copyWith(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: 0,
    decoration: TextDecoration.none,
  );

  Color _inkOf(_Toast t) => t.color == null ? panelInk(_deck.brightness) : readableOn(t.color!);

  @override
  void initState() {
    super.initState();
    _deck.addListener(_rebuild);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void dispose() {
    _deck.removeListener(_rebuild);
    for (final t in _deck.toasts) {
      t.timer?.cancel();
      t.moves = null;
    }
    _motion.dispose();
    super.dispose();
  }

  void _rebuild() => setState(_sync);

  double get _edge {
    final media = MediaQuery.of(context);
    return 10 +
        (_top ? media.padding.top : math.max(media.padding.bottom, media.viewInsets.bottom));
  }

  double get _widest => math.min(MediaQuery.sizeOf(context).width - 24, 440);

  Size _sizeOf(_Toast t) {
    final scaler = MediaQuery.textScalerOf(context);
    double wide(String text) {
      final p = TextPainter(
        text: TextSpan(text: text, style: _style),
        textDirection: _deck.direction,
        textScaler: scaler,
      )..layout();
      final w = p.width.ceilToDouble();
      p.dispose();
      return w;
    }

    final beside =
        _side * 2 + (t.icon == null ? 0 : 32) + (t.action == null ? 0 : wide(t.action!.label) + 30);
    final p = TextPainter(
      text: TextSpan(text: t.message, style: _style),
      textDirection: _deck.direction,
      textScaler: scaler,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: math.max(_widest - beside, 60));
    final size = Size(
      math.min(p.width.ceilToDouble() + 1 + beside, _widest),
      math.max(p.height + 28, 50),
    );
    p.dispose();
    return size;
  }

  void _sync() {
    var at = _edge;
    _Moves? before;
    for (final t in _deck.toasts.toList()) {
      final size = _sizeOf(t);
      final rest = at + size.height / 2;
      final moves = t.moves ??= _Moves(_motion, size, rest);
      if (moves.wide.target != size.width) _motion.to(moves.wide, size.width);
      if (moves.tall.target != size.height) _motion.to(moves.tall, size.height);
      if (t.leaving) {
        if (!t.closed.isCompleted) t.closed.complete();
        t.timer?.cancel();
        _motion.to(moves.here, 0, const MeltSpringSpec(15));
        // Drawn into the one it follows, or back into the edge.
        if (before != null) _motion.to(moves.y, before.y.target);
        continue;
      }
      if (moves.here.target != 1) _motion.to(moves.here, 1);
      if (moves.y.target != rest) _motion.to(moves.y, rest);
      if (t.fresh) {
        t.fresh = false;
        _count(t);
      }
      before = moves;
      at += size.height + _space;
    }
  }

  void _count(_Toast t) {
    t.timer?.cancel();
    final wait = t.duration;
    if (wait == null || t.leaving || t.held) return;
    // Someone who needs more time to reach the button gets it.
    if (t.action != null && MediaQuery.accessibleNavigationOf(context)) return;
    t.timer = Timer(wait, () => _deck.dismiss(t));
  }

  void _hold(_Toast t, bool held) {
    t.held = held;
    _count(t);
  }

  void _sweepUp() {
    bool gone(_Toast t) => t.leaving && (t.moves?.here.atRest ?? true);
    if (_sweeping || !_deck.toasts.any(gone)) return;
    _sweeping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sweeping = false;
      if (!mounted) return;
      for (final t in _deck.toasts.where(gone).toList()) {
        t.moves?.forget();
        _deck.drop(t);
      }
      if (mounted && _deck.entry != null) setState(() {});
    });
    // When nothing else moves there would be no frame to do it in.
    WidgetsBinding.instance.scheduleFrame();
  }

  Rect _rectOf(int i, Size size) {
    final m = _deck.toasts[i].moves!;
    final here = m.here.value;
    final first = i == 0 || _deck.toasts.take(i).every((t) => t.leaving);
    final grown = here.clamp(0.0, 1.2);
    final tall = m.tall.value;
    var y = m.y.value + m.pull.value;
    if (first) y = mix(-tall * 0.4, y, here);
    return Rect.fromCenter(
      center: Offset(size.width / 2, _top ? y : size.height - y),
      width: math.max(m.wide.value * mix(0.34, 1, smooth(0, 1, grown)), 0),
      height: math.max(tall * mix(0.6, 1, smooth(0, 0.8, grown)), 0),
    );
  }

  MeltFrame _frame(Size size) {
    final base = panelGlass(_deck.brightness);
    final toasts = _deck.toasts;
    if (toasts.isEmpty || toasts.any((t) => t.moves == null)) {
      return MeltFrame(body: Rect.zero, radius: 0, material: base, opacity: 0);
    }
    Color tintOf(_Toast t) => t.color == null ? base.tint : MeltMaterial.tinted(t.color!).tint;
    var moving = 0.0;
    for (final t in toasts) {
      moving = math.max(moving, math.sin(t.moves!.here.value.clamp(0.0, 1.0) * math.pi));
    }
    final plain = toasts.every((t) => tintOf(t) == tintOf(toasts.first));
    final body = _rectOf(0, size);
    final here = toasts.first.moves!.here.value.clamp(0.0, 1.0);
    // The neck it hangs on. It snaps before the toast has come to rest.
    final neck = body.width * 0.5 * (1 - smooth(0.25, 0.78, here)) * smooth(0, 0.05, here);
    return MeltFrame(
      body: body,
      radius: 25,
      dropRadius: 25,
      drops: [
        for (var i = 1; i < toasts.length && i < MeltFrame.maxDrops; i++)
          MeltDrop(
            _rectOf(i, size).center,
            _rectOf(i, size).size * _fade(toasts[i].moves!.here.value),
            tint: plain ? null : tintOf(toasts[i]),
          ),
        if (neck > 1)
          MeltDrop(
            Offset(size.width / 2, _top ? -4 : size.height + 4),
            Size(neck, 24 + neck * 0.1),
            tint: plain ? null : tintOf(toasts.first),
          ),
      ],
      melt: 5 + 34 * moving,
      material: flatten(base.copyWith(tint: tintOf(toasts.first)), body.size, 15),
      opacity: toasts.length == 1 ? smooth(0, 0.08, toasts.first.moves!.here.value) : 1,
    );
  }

  static double _fade(double here) => smooth(0, 0.6, here);

  Widget _words(_Toast t) {
    final ink = _inkOf(t);
    final m = t.moves!;
    final action = t.action;
    void draw(double by) {
      final drawn = t.drawn += _top ? by : -by;
      // Towards the edge it follows; away from it, it holds on.
      final to = drawn < 0 ? drawn : 14 * (1 - math.exp(-drawn / 30));
      _motion.to(m.pull, to, Springs.drag);
    }

    return Listener(
      onPointerDown: (_) => _hold(t, true),
      onPointerUp: (_) => _hold(t, false),
      onPointerCancel: (_) => _hold(t, false),
      child: MouseRegion(
        onEnter: (_) => _hold(t, true),
        onExit: (_) => _hold(t, false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) => t.drawn = m.pull.value,
          onVerticalDragUpdate: (d) => draw(d.primaryDelta!),
          onVerticalDragEnd: (d) {
            final speed = d.primaryVelocity! * (_top ? -1 : 1);
            if (-m.pull.target > 18 || speed > 260) {
              _deck.dismiss(t);
            } else {
              _motion.to(m.pull, 0, Springs.home);
            }
          },
          onVerticalDragCancel: () => _motion.to(m.pull, 0, Springs.home),
          child: Semantics(
            container: true,
            liveRegion: true,
            onDismiss: () => _deck.dismiss(t),
            child: ListenableBuilder(
              listenable: _motion,
              builder: (context, child) => Opacity(
                opacity: smooth(t.leaving ? 0.5 : 0.45, t.leaving ? 1 : 0.9, m.here.value),
                child: child,
              ),
              child: DefaultTextStyle(
                style: _style.copyWith(color: ink),
                child: IconTheme.merge(
                  data: IconThemeData(color: ink, size: 21),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Row(
                      children: [
                        if (t.icon != null) ...[
                          SizedBox.square(dimension: 22, child: Center(child: t.icon)),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: MeltText(t.message, maxLines: 3, overflow: TextOverflow.ellipsis),
                        ),
                        if (action != null) ...[
                          const SizedBox(width: 6),
                          _Action(
                            action,
                            ink: ink,
                            onPressed: () {
                              _deck.dismiss(t);
                              action.onPressed();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: _deck.direction,
    child: RepaintBoundary(
      child: CustomMultiChildLayout(
        delegate: _DeckLayout(this, _motion),
        children: [
          LayoutId(
            id: 'glass',
            child: IgnorePointer(
              child: MeltSurface(repaint: _motion, frame: _frame),
            ),
          ),
          // The newest lies on top.
          for (final t in _deck.toasts.reversed)
            LayoutId(
              key: ObjectKey(t),
              id: t,
              child: IgnorePointer(ignoring: t.leaving, child: _words(t)),
            ),
        ],
      ),
    ),
  );
}

class _DeckLayout extends MultiChildLayoutDelegate {
  _DeckLayout(this.state, Listenable relayout) : super(relayout: relayout);

  final _DeckViewState state;

  @override
  void performLayout(Size size) {
    layoutChild('glass', BoxConstraints.tight(size));
    positionChild('glass', Offset.zero);
    for (final (i, t) in state._deck.toasts.indexed) {
      if (!hasChild(t)) continue;
      final m = t.moves!;
      // The words keep their lines while the glass around them is still growing.
      final box = Size(m.wide.target, m.tall.target);
      layoutChild(t, BoxConstraints.tight(box));
      // They begin where the glass begins, also while it gets wider for them.
      final grown = (m.wide.value - box.width) / 2;
      final side = state._deck.direction == TextDirection.rtl ? grown : -grown;
      positionChild(t, state._rectOf(i, size).center - box.center(Offset.zero) + Offset(side, 0));
    }
  }

  @override
  bool shouldRelayout(_DeckLayout old) => true;
}

class _Action extends StatefulWidget {
  const _Action(this.action, {required this.ink, required this.onPressed});

  final MeltToastAction action;
  final Color ink;
  final VoidCallback onPressed;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  bool _down = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: widget.action.label,
    onTap: widget.onPressed,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (on) => setState(() => _focused = on),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: FocusRing(
          visible: _focused,
          radius: 14,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.ink.withValues(alpha: _down ? 0.26 : 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(widget.action.label, maxLines: 1),
            ),
          ),
        ),
      ),
    ),
  );
}
