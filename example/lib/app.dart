import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import 'hero.dart';
import 'strings.dart';

/// The showcase: a hero, and four scenes behind it.
class ShowcaseApp extends StatefulWidget {
  const ShowcaseApp({super.key, this.kurdish = false, this.home, this.fontFallback});

  final bool kurdish;

  /// Opens on another page than the hero.
  final Widget? home;

  /// Where tests find letters that their font does not have.
  final List<String>? fontFallback;

  @override
  State<ShowcaseApp> createState() => _ShowcaseAppState();
}

class _ShowcaseAppState extends State<ShowcaseApp> {
  late bool _kurdish = widget.kurdish;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'meltglass',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      fontFamilyFallback: widget.fontFallback,
      splashFactory: NoSplash.splashFactory,
    ),
    // The stage is above every page, so that a sweep can carry one into another.
    builder: (context, child) => Words(
      kurdish: _kurdish,
      onSwitch: () => setState(() => _kurdish = !_kurdish),
      child: Directionality(
        textDirection: _kurdish ? TextDirection.rtl : TextDirection.ltr,
        child: MeltTheme(
          brightness: Brightness.dark,
          child: MeltStage(child: child!),
        ),
      ),
    ),
    home: widget.home ?? const HeroPage(),
  );
}
