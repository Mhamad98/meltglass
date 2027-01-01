import 'package:flutter/rendering.dart';

/// A layer that can draw its children into a picture of its own.
///
/// Glass inside such a picture is placed in the picture, not on the screen.
abstract class CaptureLayer extends OffsetLayer {
  /// Creates a layer at [offset].
  CaptureLayer({super.offset});

  /// Pixels per logical pixel of the picture being drawn, or null when the
  /// children are drawn to the screen.
  double? get captureRatio;
}
