import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';
import 'showcase.dart';

const _batch = Batch.sea;

/// A finished print on a wall, and a button that can really fail.
class PublishScene extends StatefulWidget {
  const PublishScene(this.place, {super.key});

  final Place place;

  @override
  State<PublishScene> createState() => _PublishSceneState();
}

class _PublishSceneState extends State<PublishScene> with AutomaticKeepAliveClientMixin {
  bool _offline = false;
  int _shown = 0;

  void _another() => setState(() => _shown++);

  @override
  bool get wantKeepAlive => true;

  static const _wall = Pour(_batch, seed: 50, canes: 7, twist: 1.15, angle: 0.91);

  Future<void> _share() async {
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (_offline) throw StateError('offline');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final words = Words.of(context);
    final frame = widget.place.frame;
    final ink = _batch.deep;
    final title = MeltText(
      words.prints[_shown % words.prints.length],
      maxLines: 1,
      textScaler: TextScaler.noScaling,
      style: Say.big(context, (frame.wide ? 76 : 58) * frame.grow, ink),
    );
    final text = [
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: title),
      SizedBox(height: frame.flat ? 6 : 10),
      Text(words.printAbout, style: Say.body(ink, size: frame.reading)),
      const SizedBox(height: 4),
      Text(words.printBy, style: Say.body(_batch.colors[0], size: 15, strong: true)),
      SizedBox(height: frame.flat ? 14 : 22),
      // Each on a line of its own: the button changes its width while it works.
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: MeltActionButton(
          label: words.share,
          pendingLabel: words.sharing,
          successLabel: words.shared,
          errorLabel: words.shareFailed,
          size: MeltSize.lg,
          color: _batch.colors[3],
          foreground: _batch.deep,
          successColor: _batch.colors[0],
          resetAfter: const Duration(seconds: 3),
          onAction: _share,
          onError: (_, _) {},
        ),
      ),
      SizedBox(height: frame.flat ? 2 : 10),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: _NetworkSwitch(
          label: words.offline,
          value: _offline,
          onChanged: (v) => setState(() => _offline = v),
        ),
      ),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.place.glass(
          context,
          _wall,
          sheet: _batch.pale,
          tall: frame.size.height * 0.78,
          wide: 0.9,
        ),
        Padding(
          padding: frame.inset,
          child: frame.wide
              ? Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: text,
                      ),
                    ),
                    SizedBox(width: frame.flat ? 32 : 72),
                    Expanded(
                      flex: 6,
                      child: _Print(shown: _shown, onAnother: _another),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _Print(shown: _shown, onAnother: _another),
                    ),
                    SizedBox(height: 26 * frame.grow),
                    ...text,
                  ],
                ),
        ),
      ],
    );
  }
}

/// The print, and what can be done with it on a few drops of glass over its edge.
class _Print extends StatefulWidget {
  const _Print({required this.shown, required this.onAnother});

  final int shown;
  final VoidCallback onAnother;

  @override
  State<_Print> createState() => _PrintState();
}

class _PrintState extends State<_Print> {
  bool _liked = false;
  bool _saved = false;
  bool _more = false;
  int _quarters = 0;

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          child: AnimatedRotation(
            turns: _quarters / 4,
            duration: brief(context, 520),
            curve: Curves.easeInOutCubic,
            child: _Framed(widget.shown),
          ),
        ),
        MeltButtonGroup(
          label: words.printActions,
          material: MeltMaterial.clear(
            Brightness.dark,
          ).copyWith(tint: _batch.deep.withValues(alpha: 0.62), rim: 0.7),
          foreground: Colors.white,
          items: [
            MeltGroupItem(
              id: 'like',
              label: _liked ? words.liked : words.like,
              icon: Icon(_liked ? Icons.favorite_rounded : Icons.favorite_border_rounded),
              showLabel: _liked,
              color: _liked ? const Color(0xFFD9303E) : null,
              onPressed: () => setState(() => _liked = !_liked),
            ),
            MeltGroupItem(
              id: 'save',
              label: _saved ? words.saved : words.save,
              icon: Icon(_saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
              onPressed: () => setState(() => _saved = !_saved),
            ),
            if (_more) ...[
              MeltGroupItem(
                id: 'another',
                label: words.another,
                icon: const Icon(Icons.palette_outlined),
                onPressed: widget.onAnother,
              ),
              MeltGroupItem(
                id: 'turn',
                label: words.turnPrint,
                icon: const Icon(Icons.rotate_right_rounded),
                onPressed: () => setState(() => _quarters++),
              ),
            ],
            MeltGroupItem(
              id: 'more',
              label: _more ? words.less : words.more,
              icon: Icon(_more ? Icons.close_rounded : Icons.more_horiz_rounded),
              onPressed: () => setState(() => _more = !_more),
            ),
          ],
        ),
      ],
    );
  }
}

/// The print: glass under a white mat, in a thin dark frame.
class _Framed extends StatelessWidget {
  const _Framed(this.shown);

  /// Which print, counted on and on.
  final int shown;

  static const _size = Size(300, 360);
  static const _pours = [
    Pour(_batch, seed: 46, canes: 7, twist: 1.4, angle: 0.25),
    Pour(Batch.lagoon, seed: 27, canes: 8, twist: 0.9, angle: 0.47),
    Pour(Batch.furnace, seed: 12, canes: 9, twist: 1.4, angle: 0.47),
  ];

  @override
  Widget build(BuildContext context) => FittedBox(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 26),
      child: Transform.rotate(
        angle: 0.028,
        child: Container(
          width: _size.width,
          height: _size.height,
          padding: const EdgeInsets.all(7),
          decoration: const BoxDecoration(
            color: Color(0xFF04352B),
            boxShadow: [
              BoxShadow(color: Color(0x5904352B), blurRadius: 30, offset: Offset(0, 22)),
              BoxShadow(color: Color(0x4004352B), blurRadius: 5, offset: Offset(0, 3)),
            ],
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEFEBE2), Color(0xFFFFFFFF)],
                stops: [0, 0.12],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 34),
              child: AnimatedSwitcher(
                duration: brief(context, 360),
                layoutBuilder: (current, previous) =>
                    Stack(fit: StackFit.expand, children: [...previous, ?current]),
                child: Baked(
                  key: ValueKey(_index),
                  id: 'print$_index',
                  paint: _pours[_index].paint,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  int get _index => shown % _pours.length;
}

/// A small switch: a drop that rolls to the other side.
class _NetworkSwitch extends StatelessWidget {
  const _NetworkSwitch({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Say.body(_batch.deep, size: 15)),
            const SizedBox(width: 6),
            Transform.scale(
              scale: 0.82,
              child: Switch(
                value: value,
                onChanged: onChanged,
                thumbColor: const WidgetStatePropertyAll(Colors.white),
                trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                trackColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? _batch.colors[3]
                      : _batch.deep.withValues(alpha: 0.35),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
