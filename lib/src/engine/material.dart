import 'dart:ui' show Brightness, Color, lerpDouble;

import 'package:flutter/foundation.dart';

/// What a piece of glass is made of.
@immutable
class MeltMaterial {
  /// Creates a material from scratch. Start from [MeltMaterial.clear] or
  /// [MeltMaterial.tinted] and use [copyWith] unless you need every number.
  const MeltMaterial({
    required this.tint,
    required this.solid,
    this.bend = 14,
    this.bevel = 0.72,
    this.split = 0.16,
    this.zoom = 1,
    this.frost = 0,
    this.rim = 0.7,
    this.sheen = 0.3,
    this.shade = 0.1,
    this.mirror = 0.3,
    this.shadow = 0.14,
    this.shadowDrop = 5,
    this.shadowSoftness = 11,
  });

  /// Clear glass that takes its colour from what is behind it.
  factory MeltMaterial.clear([Brightness brightness = Brightness.light]) =>
      brightness == Brightness.light
      ? const MeltMaterial(tint: Color(0x52FFFFFF), solid: Color(0xFFF1F2F4))
      : const MeltMaterial(
          tint: Color(0x3D16181D),
          solid: Color(0xFF26282D),
          rim: 0.42,
          sheen: 0.12,
          shade: 0.2,
          shadow: 0.3,
        );

  /// Coloured glass. A little of the backdrop still moves through it.
  factory MeltMaterial.tinted(Color color) => MeltMaterial(
    tint: color.withValues(alpha: 0.88 * color.a),
    solid: color.withValues(alpha: 1),
    rim: 0.55,
    sheen: 0.34,
    shade: 0.42,
    mirror: 0.22,
    shadow: 0.2,
  );

  /// Laid over what shows through; its alpha is how much it covers.
  final Color tint;

  /// The opaque colour used when contrast matters more than glass.
  final Color solid;

  /// How far the rim bends the backdrop, in logical pixels.
  final double bend;

  /// How much of the glass is rim, as a share of its shorter half.
  final double bevel;

  /// How far the rim parts the colours it bends.
  final double split;

  /// Magnification of the flat part.
  final double zoom;

  /// Blur of the backdrop, as a gaussian deviation in logical pixels.
  final double frost;

  /// Strength of the bright line on the edge.
  final double rim;

  /// Light caught under the top edge.
  final double sheen;

  /// How much the glass darkens as it curves away.
  final double shade;

  /// How much of its surroundings the rim mirrors. Needs a backdrop, as [bend] does.
  final double mirror;

  /// Strength of the shadow it casts.
  final double shadow;

  /// How far below the glass its shadow falls.
  final double shadowDrop;

  /// How soft the shadow is.
  final double shadowSoftness;

  /// This material with some values replaced.
  MeltMaterial copyWith({
    Color? tint,
    Color? solid,
    double? bend,
    double? bevel,
    double? split,
    double? zoom,
    double? frost,
    double? rim,
    double? sheen,
    double? shade,
    double? mirror,
    double? shadow,
    double? shadowDrop,
    double? shadowSoftness,
  }) => MeltMaterial(
    tint: tint ?? this.tint,
    solid: solid ?? this.solid,
    bend: bend ?? this.bend,
    bevel: bevel ?? this.bevel,
    split: split ?? this.split,
    zoom: zoom ?? this.zoom,
    frost: frost ?? this.frost,
    rim: rim ?? this.rim,
    sheen: sheen ?? this.sheen,
    shade: shade ?? this.shade,
    mirror: mirror ?? this.mirror,
    shadow: shadow ?? this.shadow,
    shadowDrop: shadowDrop ?? this.shadowDrop,
    shadowSoftness: shadowSoftness ?? this.shadowSoftness,
  );

  /// The material between [a] and [b].
  static MeltMaterial lerp(MeltMaterial a, MeltMaterial b, double t) {
    if (t <= 0 || identical(a, b)) return a;
    if (t >= 1) return b;
    double d(double x, double y) => lerpDouble(x, y, t)!;
    return MeltMaterial(
      tint: Color.lerp(a.tint, b.tint, t)!,
      solid: Color.lerp(a.solid, b.solid, t)!,
      bend: d(a.bend, b.bend),
      bevel: d(a.bevel, b.bevel),
      split: d(a.split, b.split),
      zoom: d(a.zoom, b.zoom),
      frost: d(a.frost, b.frost),
      rim: d(a.rim, b.rim),
      sheen: d(a.sheen, b.sheen),
      shade: d(a.shade, b.shade),
      mirror: d(a.mirror, b.mirror),
      shadow: d(a.shadow, b.shadow),
      shadowDrop: d(a.shadowDrop, b.shadowDrop),
      shadowSoftness: d(a.shadowSoftness, b.shadowSoftness),
    );
  }
}
