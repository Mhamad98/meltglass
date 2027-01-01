import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import 'strings.dart';

const cream = Color(0xFFFFF6EA);

/// The few text styles of the app. The platform's own face, either very large or
/// plain.
abstract final class Say {
  /// One line per page. Tight in Latin; Kurdish needs room above and below its
  /// letters, and is never spaced.
  static TextStyle big(BuildContext context, double size, Color color) {
    final kurdish = Words.of(context).kurdish;
    return TextStyle(
      fontSize: kurdish ? size * 0.86 : size,
      fontWeight: FontWeight.w800,
      height: kurdish ? 1.12 : 0.95,
      letterSpacing: kurdish ? 0 : size * -0.035,
      color: color,
    );
  }

  static TextStyle body(Color color, {double size = 17, bool strong = false}) => TextStyle(
    fontSize: size,
    height: 1.4,
    fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color,
  );
}

/// How long a small change takes: no time at all with reduced motion.
Duration brief(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: milliseconds);

/// How a page is put together on the screen it is on.
class Frame {
  Frame(this.size, this.safe, this.text);

  factory Frame.of(BuildContext context, BoxConstraints box) => Frame(
    box.biggest,
    // Not the padding: that goes away when the keyboard comes, and the page would jump.
    MediaQuery.viewPaddingOf(context),
    MediaQuery.textScalerOf(context).scale(16) / 16,
  );

  final Size size;
  final EdgeInsets safe;

  /// The text scale.
  final double text;

  /// Side by side instead of one under the other.
  bool get wide => size.width > size.height * 1.05;

  /// A phone on its side.
  bool get flat => size.height < 480;

  /// How much larger than on a phone things may be.
  double get grow =>
      wide ? (size.height / 720).clamp(0.5, 1.5) : (size.width / 393).clamp(0.85, 1.7);

  /// The size of running text.
  double get reading => wide ? (flat ? 16 : 19) : 17 * grow.clamp(0.94, 1.25);

  /// Large enough for larger words.
  bool get roomy => size.shortestSide >= 600;

  double get side => roomy ? 56 : (size.width < 380 ? 20 : 24);

  /// Below the top bar, clear of the page marks and the system's bars.
  EdgeInsetsDirectional get inset => EdgeInsetsDirectional.fromSTEB(
    side + safe.left,
    safe.top + (flat ? 60 : 72),
    side + safe.right + (flat ? 64 : 0),
    safe.bottom + (flat ? 16 : 28),
  );
}

/// A small pill of dark glass for the things that are not the point of a page.
class GlassChip extends StatefulWidget {
  const GlassChip({
    super.key,
    required this.child,
    required this.hint,
    required this.tint,
    required this.onTap,
    this.on,
  });

  final Widget child;
  final String hint;

  /// Set for a chip that switches something on and off.
  final bool? on;
  final Color tint;
  final VoidCallback onTap;

  @override
  State<GlassChip> createState() => _GlassChipState();
}

class _GlassChipState extends State<GlassChip> with SingleTickerProviderStateMixin {
  late final MeltMotion _motion = MeltMotion(vsync: this);
  late final MeltTouch _touch = MeltTouch(_motion, reach: 9);
  bool _focused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  MeltFrame _frame(Size size) => MeltFrame(
    body: _touch.shape((Offset.zero & size).deflate(3)),
    radius: size.height,
    press: _touch.light(size.height),
    material: MeltMaterial.clear(Brightness.dark).copyWith(
      tint: widget.tint.withValues(alpha: 0.78),
      rim: _focused ? 1.4 : 0.5,
      bend: 8,
      shadow: 0.2,
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: widget.hint,
    toggled: widget.on,
    excludeSemantics: true,
    onTap: widget.onTap,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      child: MeltTouchArea(
        touch: _touch,
        onTap: widget.onTap,
        child: MeltSurface(
          repaint: _motion,
          frame: _frame,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ListenableBuilder(
                listenable: _motion,
                builder: (context, child) => Transform.translate(offset: _touch.pull, child: child),
                child: Center(widthFactor: 1, heightFactor: 1, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Switches between the two languages.
class LanguageChip extends StatelessWidget {
  const LanguageChip({super.key, required this.tint});

  final Color tint;

  @override
  Widget build(BuildContext context) {
    final words = Words.of(context);
    return GlassChip(
      tint: tint,
      hint: words.otherLanguageHint,
      onTap: words.onSwitch,
      child: Text(words.otherLanguage, style: Say.body(Colors.white, size: 15, strong: true)),
    );
  }
}

/// A plain line that can be tapped, in line with the text around it.
class QuietButton extends StatelessWidget {
  const QuietButton(this.label, {super.key, required this.color, required this.onTap});

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: const Size(44, 44),
      padding: EdgeInsets.zero,
    ),
    child: Text(label, style: Say.body(color, size: 15)),
  );
}
