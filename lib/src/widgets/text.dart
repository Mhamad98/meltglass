import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../engine/motion.dart';

/// Text that melts into the next one when it changes.
///
/// What both texts share stays and glides to its new place. The rest of the old
/// text runs together like liquid, and the new one gathers out of it, letter by
/// letter. Scripts whose letters are joined, such as Arabic and Kurdish, gather
/// word by word, so that no word is ever torn apart.
///
/// Anywhere between two changes this is a plain [Text]: the same layout, the
/// same semantics, and no cost.
///
/// ```dart
/// MeltText(paid ? 'Paid' : 'Paying', style: const TextStyle(fontSize: 20))
/// ```
class MeltText extends StatefulWidget {
  /// Creates a text.
  const MeltText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.semanticsLabel,
  });

  /// What it says.
  final String text;

  /// How it looks. Merged with the [DefaultTextStyle], as in [Text].
  final TextStyle? style;

  /// Which side stays in place when the next text is wider or narrower.
  final TextAlign textAlign;

  /// As in [Text].
  final int? maxLines;

  /// As in [Text].
  final bool? softWrap;

  /// As in [Text].
  final TextOverflow? overflow;

  /// As in [Text].
  final TextScaler? textScaler;

  /// As in [Text].
  final String? semanticsLabel;

  @override
  State<MeltText> createState() => _MeltTextState();
}

/// How long a change takes, in milliseconds.
const _length = 540.0;

class _MeltTextState extends State<MeltText> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _length.round()),
    value: 1,
  );

  // How far the text that is replaced now had come.
  double _had = 1;

  @override
  void didUpdateWidget(MeltText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
    } else {
      _had = _time.value;
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Melting(
    text: widget.text,
    time: _time,
    had: _had,
    child: Text(
      widget.text,
      style: widget.style,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      softWrap: widget.softWrap,
      overflow: widget.overflow,
      textScaler: widget.textScaler,
      semanticsLabel: widget.semanticsLabel,
    ),
  );
}

class _Melting extends SingleChildRenderObjectWidget {
  const _Melting({
    required this.text,
    required this.time,
    required this.had,
    required Widget super.child,
  });

  final String text;
  final Animation<double> time;
  final double had;

  @override
  RenderMeltText createRenderObject(BuildContext context) => RenderMeltText(text, time);

  // Runs before the child is updated: the paragraph below still holds the old text.
  @override
  void updateRenderObject(BuildContext context, RenderMeltText renderObject) =>
      renderObject.change(text, had);
}

/// The pieces a text gathers from, as ranges of it: single letters, or whole words
/// where the letters of a script hang together.
@visibleForTesting
List<TextRange> meltPieces(String text) {
  final pieces = <TextRange>[];
  for (final word in RegExp(r'\S+\s*|^\s+').allMatches(text)) {
    final chars = word[0]!;
    if (chars.runes.any(_joined)) {
      pieces.add(TextRange(start: word.start, end: word.end));
      continue;
    }
    var at = word.start;
    for (final letter in chars.characters) {
      // A space belongs to the letter before it.
      if (letter.trim().isEmpty && at > word.start) {
        pieces.last = TextRange(start: pieces.last.start, end: at + letter.length);
      } else {
        pieces.add(TextRange(start: at, end: at + letter.length));
      }
      at += letter.length;
    }
  }
  return pieces;
}

// Arabic, Syriac, N'Ko and their neighbours, the scripts of India up to Sinhala,
// Mongolian, and the Arabic presentation forms.
bool _joined(int rune) =>
    (rune >= 0x0600 && rune <= 0x0DFF) ||
    (rune >= 0x1800 && rune <= 0x18AF) ||
    (rune >= 0xFB50 && rune <= 0xFDFF) ||
    (rune >= 0xFE70 && rune <= 0xFEFE);

/// For each piece of the new text the piece of the old one that it already is.
@visibleForTesting
Map<int, int> meltKept(List<String> from, List<String> to) {
  final kept = <int, int>{};
  bool same(int a, int b) => from[a].trimRight() == to[b].trimRight();
  if (from.length == to.length) {
    for (var i = 0; i < to.length; i++) {
      if (same(i, i)) kept[i] = i;
    }
    return kept;
  }
  final most = math.min(from.length, to.length);
  var head = 0;
  while (head < most && same(head, head)) {
    kept[head] = head++;
  }
  var tail = 0;
  while (tail < most - head && same(from.length - 1 - tail, to.length - 1 - tail)) {
    tail++;
  }
  // One letter at the end that happens to be the same is not worth a journey,
  // a whole word is.
  if (tail > 1 || (tail == 1 && to.last.trimRight().length > 1)) {
    for (var i = 1; i <= tail; i++) {
      kept[to.length - i] = from.length - i;
    }
  }
  return kept;
}

/// Paints the change from one paragraph to the next.
class RenderMeltText extends RenderProxyBox {
  /// Creates the render object behind [MeltText].
  RenderMeltText(this._text, this._time);

  String _text;
  final Animation<double> _time;

  TextPainter? _from;
  Size _fromSize = Size.zero;
  double _fromShown = 1;

  TextPainter? _to;
  InlineSpan? _toSpan;
  _Plan? _plan;

  /// The text becomes [text]. The one before it was shown by [had].
  void change(String text, double had) {
    if (text == _text) return;
    _text = text;
    _dropFrom();
    final old = _paragraph;
    if (old == null || !old.hasSize) return;
    _fromSize = old.size;
    _fromShown = smooth(0.1, 0.8, had);
    _from = _painterOf(old)..layout(minWidth: old.size.width, maxWidth: old.size.width);
  }

  RenderParagraph? get _paragraph {
    RenderObject? at = child;
    while (at != null && at is! RenderParagraph) {
      RenderObject? next;
      at.visitChildren((c) => next ??= c);
      at = next;
    }
    return at as RenderParagraph?;
  }

  static TextPainter _painterOf(RenderParagraph p) => TextPainter(
    text: p.text,
    textAlign: p.textAlign,
    textDirection: p.textDirection,
    textScaler: p.textScaler,
    maxLines: p.maxLines,
    ellipsis: p.overflow == TextOverflow.ellipsis ? '\u2026' : null,
    locale: p.locale,
    strutStyle: p.strutStyle,
    textWidthBasis: p.textWidthBasis,
    textHeightBehavior: p.textHeightBehavior,
  );

  void _dropFrom() {
    _from?.dispose();
    _from = null;
    _plan = null;
  }

  void _dropTo() {
    _to?.dispose();
    _to = null;
    _toSpan = null;
    _plan = null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _time.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _time.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    // Its lines may have broken elsewhere.
    _dropTo();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final from = _from;
    final now = _paragraph;
    if (_time.value >= 1 || from == null || now == null) {
      if (_time.value >= 1) {
        _dropFrom();
        _dropTo();
      }
      super.paint(context, offset);
      return;
    }
    if (_toSpan != now.text) {
      _to?.dispose();
      _toSpan = now.text;
      _to = _painterOf(now)..layout(minWidth: now.size.width, maxWidth: now.size.width);
    }
    final side = switch (now.textAlign) {
      TextAlign.left || TextAlign.justify => 0.0,
      TextAlign.right => 1.0,
      TextAlign.center => 0.5,
      TextAlign.start => now.textDirection == TextDirection.ltr ? 0.0 : 1.0,
      TextAlign.end => now.textDirection == TextDirection.ltr ? 1.0 : 0.0,
    };
    final shift = Offset((now.size.width - _fromSize.width) * side, 0);
    final plan = _plan ??= _Plan(from, _to!, shift);
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    _paintChange(canvas, from, _to!, shift, plan, _time.value * _length);
    canvas.restore();
  }

  void _paintChange(
    Canvas canvas,
    TextPainter from,
    TextPainter to,
    Offset shift,
    _Plan plan,
    double ms,
  ) {
    final em = to.textScaler.scale(to.text?.style?.fontSize ?? 14);
    final all = (Offset.zero & size).expandToInclude(shift & _fromSize).inflate(em * 0.9);

    // A liquid has an edge: what is somewhat there is there, and what is less is not.
    // That joins the blurred shapes into drops. The edge softens again before the end.
    const level = 0.35;
    final edge = 1 + 5 * smooth(0, 70, ms) * (1 - smooth(300, 520, ms));
    final through = to.text?.style?.color?.a ?? 1;
    if (through <= 0) return;
    final solid = through > 0.996;
    void liquid() => canvas.saveLayer(
      all,
      Paint()
        // Counted from full cover, whatever the colour lets through.
        ..colorFilter = ColorFilter.matrix([
          ...const [1, 0, 0, 0, 0],
          ...const [0, 1, 0, 0, 0],
          ...const [0, 0, 1, 0, 0],
          ...[0, 0, 0, edge / through, level * (1 - edge) * 255],
        ]),
    );

    void soft(Rect bounds, double blur, double shown, VoidCallback draw) {
      if (shown <= 0.004) return;
      if (blur < 0.15 && shown > 0.996) return draw();
      canvas.saveLayer(
        bounds.inflate(blur * 3 + 1),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, math.min(shown, 1))
          ..imageFilter = blur < 0.15
              ? null
              : ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
      );
      draw();
      canvas.restore();
    }

    void piece(Path clip, TextPainter text, Offset at) {
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        // Without antialiasing, so that two pieces side by side show no seam.
        ..clipPath(clip, doAntiAlias: false);
      text.paint(canvas, Offset.zero);
      canvas.restore();
    }

    // What stays is never liquid. It lies below what runs over it.
    final travelled = Curves.easeInOutCubic.transform((ms / 340).clamp(0.0, 1.0));
    for (final (clip, by) in plan.kept) {
      piece(clip, to, by * (1 - travelled));
    }
    if (!solid) canvas.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, through));
    liquid();
    final leave = smooth(0, 260, ms);
    final gone = plan.gone;
    if (gone != null) {
      soft(
        gone.getBounds().shift(shift),
        em * 0.2 * leave,
        (1 - smooth(70, 270, ms)) * _fromShown,
        () => piece(gone, from, shift + Offset(0, em * 0.12 * leave)),
      );
    }
    final apart = math.min(24.0, 190 / math.max(plan.fresh.length, 1));
    for (final (i, clip) in plan.fresh.indexed) {
      final t = ((ms - 40 - i * apart) / 260).clamp(0.0, 1.0);
      if (t <= 0) break;
      final came = Curves.easeOutCubic.transform(t);
      soft(
        clip.getBounds(),
        em * 0.22 * (1 - came),
        math.min(t * 2.6, 1),
        () => piece(clip, to, Offset(0, em * 0.2 * (1 - came))),
      );
    }
    canvas.restore();
    if (!solid) canvas.restore();
  }

  @override
  void dispose() {
    _dropFrom();
    _dropTo();
    super.dispose();
  }
}

/// What stays, what goes and what comes, as areas of the two paragraphs.
///
/// A piece is always the whole paragraph seen through an area. So its letters keep
/// the shapes and the places they have in the text, and the last frame is exactly
/// the text at rest.
class _Plan {
  _Plan(TextPainter from, TextPainter to, Offset shift) {
    // A text that was cut short has an ellipsis that belongs to no letter.
    final whole = from.didExceedMaxLines || to.didExceedMaxLines;
    final old = from.plainText;
    final now = to.plainText;
    final a = whole ? [TextRange(start: 0, end: old.length)] : meltPieces(old);
    final b = whole ? [TextRange(start: 0, end: now.length)] : meltPieces(now);
    final same = whole
        ? const <int, int>{}
        : meltKept([for (final r in a) r.textInside(old)], [for (final r in b) r.textInside(now)]);

    Path? areaOf(TextPainter painter, TextRange range) {
      if (whole) {
        return Path()..addRect((Offset.zero & painter.size).inflate(painter.height * 0.3));
      }
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: range.start, extentOffset: range.end),
        boxHeightStyle: ui.BoxHeightStyle.max,
      );
      if (boxes.isEmpty) return null;
      final path = Path();
      for (final box in boxes) {
        final r = box.toRect();
        // Tails and hats reach out of the line, and at both ends out of the text.
        path.addRect(
          Rect.fromLTRB(
            r.left <= 1 ? r.left - r.height * 0.2 : r.left,
            r.top - r.height * 0.2,
            r.right >= painter.width - 1 ? r.right + r.height * 0.2 : r.right,
            r.bottom + r.height * 0.2,
          ),
        );
      }
      return path;
    }

    final stays = same.values.toSet();
    for (final (i, range) in a.indexed) {
      if (stays.contains(i)) continue;
      final area = areaOf(from, range);
      if (area != null) (gone ??= Path()).addPath(area, Offset.zero);
    }

    final fresh = <Path>[];
    for (final (i, range) in b.indexed) {
      final area = areaOf(to, range);
      if (area == null) continue;
      final was = same[i];
      if (was == null) {
        fresh.add(area);
        continue;
      }
      // Measured at the letters themselves: a space after them may have come or gone.
      Offset place(TextPainter p, TextRange r, String s) {
        final int end = r.start + math.max(1, r.textInside(s).trimRight().length);
        final boxes = p.getBoxesForSelection(TextSelection(baseOffset: r.start, extentOffset: end));
        return boxes.isEmpty ? Offset.zero : boxes.first.toRect().topLeft;
      }

      final by = place(from, a[was], old) + shift - place(to, range, now);
      // Those that go the same way are drawn together.
      final along = kept.indexWhere((k) => (k.$2 - by).distance < 0.05);
      if (along < 0) {
        kept.add((area, by));
      } else {
        kept[along].$1.addPath(area, Offset.zero);
      }
    }

    // Every piece has a layer of its own for a moment: a long text comes in groups.
    final group = (fresh.length / _most).ceil();
    for (var i = 0; i < fresh.length; i += group) {
      final path = Path();
      for (final p in fresh.skip(i).take(group)) {
        path.addPath(p, Offset.zero);
      }
      this.fresh.add(path);
    }
  }

  static const _most = 14;

  Path? gone;
  final List<(Path, Offset)> kept = [];
  final List<Path> fresh = [];
}
