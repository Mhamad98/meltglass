import 'dart:ui' show Brightness, Color;

import '../engine/material.dart';

/// The glass of a thumb on a track: milk while it lies still, and a lens that
/// shows the track through itself while it is held.
class ThumbGlass {
  /// Creates the glass of a thumb [height] tall.
  ThumbGlass(Brightness brightness, double height)
    : rest = MeltMaterial.clear(brightness).copyWith(
        tint: const Color(0xF0FFFFFF),
        solid: const Color(0xFFFFFFFF),
        rim: 0.7,
        mirror: 0,
        shadow: 0.2,
        shadowDrop: 2,
        shadowSoftness: 6,
      ),
      held = MeltMaterial.clear(brightness).copyWith(
        tint: const Color(0x0FFFFFFF),
        solid: const Color(0xFFFFFFFF),
        bend: height * 0.4,
        bevel: 0.86,
        split: 0.1,
        zoom: 1.1,
        rim: 0.95,
        sheen: 0.24,
        shade: 0.16,
        mirror: 0.2,
        shadow: 0.24,
        shadowDrop: 4,
        shadowSoftness: 9,
      );

  /// Lying still.
  final MeltMaterial rest;

  /// Under a finger.
  final MeltMaterial held;

  /// The glass when it is held by [amount], from 0 to 1.
  MeltMaterial at(double amount) => MeltMaterial.lerp(rest, held, amount.clamp(0.0, 1.0));
}
