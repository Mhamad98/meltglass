import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';
import '../wordmark.dart';
import 'evening.dart';
import 'home.dart';
import 'maker.dart';
import 'publish.dart';
import 'ticket.dart';

/// Five scenes, one under the other. Each is a full screen.
class ShowcasePage extends StatefulWidget {
  const ShowcasePage({super.key, this.initial = 0});

  final int initial;

  @override
  State<ShowcasePage> createState() => _ShowcasePageState();
}

class _ShowcasePageState extends State<ShowcasePage> {
  late final PageController _pages = PageController(initialPage: widget.initial);
  late int _page = widget.initial;
  DateTime _lastWheel = DateTime(0);

  static const _deeps = [
    Color(0xFF07123D),
    Color(0xFF3A0E2E),
    Color(0xFF04352B),
    Color(0xFF1E0C3F),
    Color(0xFF26101C),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (page < 0 || page >= _deeps.length || !_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 620),
        curve: Curves.easeInOutCubicEmphasized,
      );
    }
  }

  // A wheel turns one page at a time instead of stopping between two.
  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final now = DateTime.now();
      final by = (event as PointerScrollEvent).scrollDelta.dy;
      if (by.abs() < 4 || now.difference(_lastWheel).inMilliseconds < 700) return;
      _lastWheel = now;
      _go(_page + by.sign.toInt());
    });
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _go(_page + 1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _go(_page - 1),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        // The one page with a field makes room for the keyboard itself.
        resizeToAvoidBottomInset: false,
        backgroundColor: _deeps[_page],
        body: LayoutBuilder(
          builder: (context, box) {
            final frame = Frame.of(context, box);
            return Stack(
              children: [
                ScrollConfiguration(
                  behavior: const MaterialScrollBehavior().copyWith(
                    dragDevices: PointerDeviceKind.values.toSet(),
                    scrollbars: false,
                    overscroll: false,
                  ),
                  child: PageView.builder(
                    controller: _pages,
                    scrollDirection: Axis.vertical,
                    allowImplicitScrolling: true,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemCount: _deeps.length,
                    itemBuilder: (context, i) {
                      final place = Place(frame, _pages, i);
                      return Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerSignal: _wheel,
                        child: switch (i) {
                          0 => TicketScene(place),
                          1 => EveningScene(place),
                          2 => PublishScene(place),
                          3 => HomeScene(place),
                          _ => MakerScene(place),
                        },
                      );
                    },
                  ),
                ),
                PositionedDirectional(
                  top: frame.safe.top + 10,
                  start: frame.side - 8 + frame.safe.left,
                  child: GlassChip(
                    tint: _deeps[_page],
                    hint: Words.of(context).home,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const MeltMark(height: 22, color: cream),
                  ),
                ),
                PositionedDirectional(
                  top: frame.safe.top + 10,
                  end: frame.side - 8 + frame.safe.right,
                  child: LanguageChip(tint: _deeps[_page]),
                ),
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: frame.safe.right,
                  child: Center(
                    child: _Marks(page: _page, light: _page != 2, onTap: _go),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Where a scene is: on which screen, and how far from the middle of it.
class Place {
  const Place(this.frame, this.pages, this.index);

  final Frame frame;
  final PageController pages;
  final int index;

  double _away() {
    if (!pages.hasClients || !pages.position.haveDimensions) return 0;
    return index - pages.page!;
  }

  static const _bleed = 0.06;

  /// How much of a picture is above the screen while its page is at rest.
  double get hidden => frame.size.height * _bleed;

  /// The picture behind a scene. It moves a little slower than the page.
  Widget art(BuildContext context, Object id, void Function(Canvas, Size) paint) => Baked(
    key: ValueKey(id),
    id: (index, id),
    paint: paint,
    mirrored: Directionality.of(context) == TextDirection.rtl,
    bleed: _bleed,
    moves: pages,
    shift: () => -_away(),
  );

  /// The same from a pour, with a calm sheet for the words: under them on a tall
  /// screen, on their side of a wide one. [tall] is how far up the words reach.
  Widget glass(
    BuildContext context,
    Pour pour, {
    required Color sheet,
    required double tall,
    double wide = 0.5,
    void Function(Canvas canvas, Size size)? over,
  }) {
    final height = frame.size.height * (1 + _bleed * 2);
    final calm = frame.wide
        ? Sheet(0.5, 0.5 - wide, sheet)
        : Sheet(0.25, 0.5 - (tall + hidden) / height, sheet);
    return art(context, (pour, calm.start.toStringAsFixed(2), calm.angle), (canvas, size) {
      pour.under([calm]).paint(canvas, size);
      over?.call(canvas, size);
    });
  }
}

/// Which page this is, and a way to the others.
class _Marks extends StatelessWidget {
  const _Marks({required this.page, required this.light, required this.onTap});

  final int page;
  final bool light;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final names = Words.of(context).scenes;
    final color = light ? Colors.white : const Color(0xFF04352B);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, name) in names.indexed)
          Semantics(
            button: true,
            selected: i == page,
            label: name,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                  child: AnimatedContainer(
                    duration: brief(context, 260),
                    curve: Curves.easeOutCubic,
                    width: 4,
                    height: i == page ? 30 : 12,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: i == page ? 1 : 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
