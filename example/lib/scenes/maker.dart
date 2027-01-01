import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:meltglass/meltglass.dart';

import '../art.dart';
import '../look.dart';
import '../strings.dart';
import 'showcase.dart';

enum Control { slide, button, group }

/// What has been chosen: one control, and the Dart that makes it.
@immutable
class Recipe {
  const Recipe({this.control = Control.slide, this.size = MeltSize.lg, this.glass = 0});

  final Control control;
  final MeltSize size;

  /// Which of [colors], and with it which glass lies behind.
  final int glass;

  /// The first is no colour at all: clear glass.
  static const colors = <Color?>[
    null,
    Color(0xFFFF3D1F),
    Color(0xFF1238E6),
    Color(0xFF0B6B4F),
    Color(0xFFFFB300),
  ];

  /// The art behind each colour, picked so that the two stand apart.
  static const pours = [
    Pour(Batch.furnace, seed: 12, canes: 9, twist: 1.4, angle: 0.47),
    Pour(Batch.lagoon, seed: 27, canes: 8, twist: 0.9, angle: 0.47),
    Pour(Batch.furnace, seed: 9, canes: 6, twist: 1.4, angle: 0.91),
    Pour(Batch.furnace, seed: 11, canes: 8, twist: 1.15, angle: 0.25),
    Pour(Batch.lagoon, seed: 24, canes: 9, twist: 1.15, angle: 0.91),
  ];

  Color? get color => colors[glass];
  Batch get batch => pours[glass].batch;

  /// The track of the slide: the dark of the glass behind it.
  Color get track => batch.deep.withValues(alpha: 0.88);

  Recipe copyWith({Control? control, MeltSize? size, int? glass}) =>
      Recipe(control: control ?? this.control, size: size ?? this.size, glass: glass ?? this.glass);

  static String _hex(Color c) =>
      'const Color(0x${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()})';

  /// Exactly what [build] makes.
  String code(String label, Words words) => switch (control) {
    Control.group => [
      'MeltButtonGroup(',
      '  size: MeltSize.${size.name},',
      if (color != null) '  color: ${_hex(color!)},',
      '  items: [',
      "    MeltGroupItem(label: '${words.like}',",
      '      icon: const Icon(Icons.favorite), onPressed: like),',
      "    MeltGroupItem(label: '${words.save}',",
      '      icon: const Icon(Icons.bookmark), onPressed: save),',
      "    MeltGroupItem(label: '$label', onPressed: send),",
      '  ],',
      ')',
    ],
    _ => [
      if (control == Control.slide) 'MeltSlideToConfirm(' else 'MeltActionButton(',
      "  label: '$label',",
      '  size: MeltSize.${size.name},',
      if (color != null) '  color: ${_hex(color!)},',
      if (control == Control.slide) '  trackColor: ${_hex(track)},',
      '  resetAfter: const Duration(seconds: 2),',
      if (control == Control.slide) '  onConfirm: send,' else '  onAction: send,',
      ')',
    ],
  }.join('\n');

  Widget build(String label, Words words, Future<void> Function() send) {
    const defaultFill = Color(0xFF2F87FF);
    return switch (control) {
      Control.slide => MeltSlideToConfirm(
        label: label,
        size: size,
        color: color ?? defaultFill,
        trackColor: track,
        resetAfter: const Duration(seconds: 2),
        hint: false,
        onConfirm: send,
      ),
      Control.button => MeltActionButton(
        label: label,
        size: size,
        color: color,
        resetAfter: const Duration(seconds: 2),
        onAction: send,
      ),
      Control.group => MeltButtonGroup(
        size: size,
        color: color,
        items: [
          MeltGroupItem(label: words.like, icon: const Icon(Icons.favorite), onPressed: () {}),
          MeltGroupItem(label: words.save, icon: const Icon(Icons.bookmark), onPressed: () {}),
          MeltGroupItem(label: label, onPressed: send),
        ],
      ),
    };
  }
}

/// One live control, a few choices, and its code.
class MakerScene extends StatefulWidget {
  const MakerScene(this.place, {super.key});

  final Place place;

  @override
  State<MakerScene> createState() => _MakerSceneState();
}

class _MakerSceneState extends State<MakerScene> with AutomaticKeepAliveClientMixin {
  Recipe _recipe = const Recipe();

  @override
  bool get wantKeepAlive => true;

  void _set(Recipe recipe) => setState(() => _recipe = recipe);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final words = Words.of(context);
    final frame = widget.place.frame;
    final tight = frame.size.height < 700;
    final roomy = frame.roomy;
    final label = _recipe.control == Control.slide ? words.makerSlide : words.makerButton;
    final panel =
        (roomy ? 520.0 : (tight ? 352.0 : 424.0)) + 40 * (frame.text - 1) + frame.safe.bottom;

    final live = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _recipe.build(
          label,
          words,
          () => Future<void>.delayed(const Duration(milliseconds: 1100)),
        ),
      ),
    );
    final choices = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!frame.flat)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              words.maker,
              textScaler: TextScaler.noScaling,
              style: Say.big(context, tight ? 34 : (frame.wide ? 64 : 46) * frame.grow, cream),
            ),
          ),
        SizedBox(height: tight ? 4 : (roomy ? 24 : 12)),
        _Row(
          name: words.kind,
          children: [
            for (final (control, name) in [
              (Control.slide, words.slide),
              (Control.button, words.button),
              (Control.group, words.group),
            ])
              _Word(
                name,
                _recipe.control == control,
                () => _set(_recipe.copyWith(control: control)),
              ),
          ],
        ),
        _Row(
          name: words.size,
          children: [
            for (final size in MeltSize.values)
              _Word(
                words.digits('${size.height.round()}'),
                _recipe.size == size,
                () => _set(_recipe.copyWith(size: size)),
              ),
          ],
        ),
        _Row(
          name: words.colour,
          children: [
            for (final (i, color) in Recipe.colors.indexed)
              _Swatch(
                color,
                words.colours[i],
                _recipe.glass == i,
                () => _set(_recipe.copyWith(glass: i)),
              ),
          ],
        ),
        SizedBox(height: tight ? 6 : (roomy ? 28 : 14)),
        Flexible(
          child: _Code(
            _recipe.code(label, words),
            words: words,
            batch: _recipe.batch,
            size: roomy ? 16 : 13,
            beside: frame.flat,
          ),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: brief(context, 360),
          layoutBuilder: (current, previous) =>
              Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: KeyedSubtree(
            key: ValueKey(_recipe.glass),
            child: widget.place.glass(
              context,
              Recipe.pours[_recipe.glass],
              sheet: _recipe.batch.deep,
              tall: panel - 10,
              wide: frame.flat ? 0.45 : 0.52,
            ),
          ),
        ),
        Padding(
          padding: frame.inset,
          child: frame.wide
              ? Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 600),
                          child: choices,
                        ),
                      ),
                    ),
                    SizedBox(width: frame.size.width * (frame.flat ? 0.08 : 0.12)),
                    Expanded(child: live),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: live),
                    const SizedBox(height: 64),
                    SizedBox(height: panel - frame.safe.bottom - 28, child: choices),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.name, required this.children});

  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(name, style: Say.body(cream.withValues(alpha: 0.8), size: 15)),
        ),
      ),
      ...children,
    ],
  );
}

/// A choice written out. The chosen one is set in solid.
class _Word extends StatelessWidget {
  const _Word(this.text, this.chosen, this.onTap);

  final String text;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    checked: chosen,
    child: InkResponse(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: brief(context, 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: cream.withValues(alpha: chosen ? 1 : 0),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: Say.body(chosen ? const Color(0xFF17060C) : cream, size: 15, strong: chosen),
          ),
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.color, this.name, this.chosen, this.onTap);

  final Color? color;
  final String name;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    checked: chosen,
    label: name,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: AnimatedContainer(
            duration: brief(context, 180),
            width: chosen ? 34 : 26,
            height: chosen ? 34 : 26,
            padding: EdgeInsets.all(chosen ? 4 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: cream, width: chosen ? 2 : 1),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                gradient: color == null
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xCCFFFFFF), Color(0x1AFFFFFF)],
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The code, always left to right, and a way to take it along.
class _Code extends StatefulWidget {
  const _Code(
    this.code, {
    required this.words,
    required this.batch,
    required this.size,
    required this.beside,
  });

  final double size;

  /// Puts the button next to the code where there is no room under it.
  final bool beside;
  final String code;
  final Words words;
  final Batch batch;

  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> {
  bool _copied = false;

  @override
  void didUpdateWidget(_Code old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code) _copied = false;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (mounted) setState(() => _copied = true);
  }

  // Types and named values stand out, the rest is plain.
  TextSpan get _span {
    final accent = widget.batch.colors[2];
    final soft = widget.batch.colors[1];
    final spans = <TextSpan>[];
    widget.code.splitMapJoin(
      RegExp(r"'[^']*'|\b[A-Z]\w*|0x[0-9A-F]+"),
      onMatch: (m) {
        final text = m[0]!;
        final value = text.startsWith("'") || text.startsWith('0x');
        spans.add(
          TextSpan(
            text: text,
            style: TextStyle(color: value ? soft : accent),
          ),
        );
        return '';
      },
      onNonMatch: (text) {
        spans.add(TextSpan(text: text));
        return '';
      },
    );
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) => Flex(
    direction: widget.beside ? Axis.horizontal : Axis.vertical,
    mainAxisSize: widget.beside ? MainAxisSize.max : MainAxisSize.min,
    crossAxisAlignment: widget.beside ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Flexible(
        fit: widget.beside ? FlexFit.tight : FlexFit.loose,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: Text.rich(
              _span,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: 'Menlo',
                fontFamilyFallback: [
                  'Roboto Mono',
                  'monospace',
                  ...?DefaultTextStyle.of(context).style.fontFamilyFallback,
                ],
                fontSize: widget.size,
                height: 1.45,
                color: cream,
              ),
            ),
          ),
        ),
      ),
      const SizedBox.square(dimension: 8),
      Semantics(
        label: widget.words.copy,
        button: true,
        child: OutlinedButton(
          onPressed: _copy,
          style: OutlinedButton.styleFrom(
            foregroundColor: cream,
            side: BorderSide(color: cream.withValues(alpha: 0.55)),
            shape: const StadiumBorder(),
            padding: EdgeInsets.symmetric(horizontal: widget.beside ? 0 : 16),
            minimumSize: const Size(44, 40),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 17),
              if (!widget.beside) ...[
                const SizedBox(width: 8),
                MeltText(
                  _copied ? widget.words.copied : widget.words.copy,
                  style: Say.body(cream, size: 15, strong: true),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  );
}
