import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// How much glass a surface draws.
enum MeltTier {
  /// Bends what is behind it. Needs Impeller.
  full,

  /// The same shapes, light and motion without reading the backdrop.
  lite,

  /// An opaque fill, for people who ask for more contrast.
  solid,
}

/// Loads the package's shaders.
abstract final class Meltglass {
  static ui.FragmentProgram? _backdrop;
  static ui.FragmentProgram? _lite;
  static ui.FragmentProgram? _picture;
  static ui.FragmentProgram? _stage;
  static Future<void>? _loading;
  static final ValueNotifier<bool> _ready = ValueNotifier(false);

  /// The best tier this renderer can draw.
  static MeltTier get bestTier =>
      ui.ImageFilter.isShaderFilterSupported ? MeltTier.full : MeltTier.lite;

  /// Loads the shaders ahead of the first frame.
  ///
  /// Optional: call it before `runApp` and the first frame is glass already.
  /// Without it the first frame is drawn as a plain tinted shape.
  static Future<void> precache() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      _lite = await _program('glass_lite');
      _picture = await _program('glass_picture');
      if (ui.ImageFilter.isShaderFilterSupported) {
        _backdrop = await _program('glass_backdrop');
      }
      _stage = await _program('stage');
      _ready.value = true;
      unawaited(_warm());
    } catch (error, stack) {
      // The controls stay usable: they keep the plain look.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'meltglass',
          context: ErrorDescription('while loading the glass shaders'),
        ),
      );
    }
  }

  // The GPU prepares a shader the first time it is drawn, which would cost the
  // first wave a few frames. So each is drawn once, small and out of sight.
  static Future<void> _warm() async {
    const size = 16;
    const area = ui.Rect.fromLTWH(0, 0, 16, 16);
    ui.Image? blank;
    final shaders = <ui.FragmentShader>[];
    try {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
      final white = recorder.endRecording();
      blank = await white.toImage(size, size);
      white.dispose();

      final flat = ui.PictureRecorder();
      final canvas = ui.Canvas(flat);
      final lite = _lite!.fragmentShader();
      final stage = _stage!.fragmentShader();
      shaders.addAll([lite, stage]);
      for (var i = 0; i < 6; i++) {
        stage.setImageSampler(i, blank, filterQuality: ui.FilterQuality.low);
      }
      canvas
        ..drawRect(area, ui.Paint()..shader = lite)
        ..drawRect(area, ui.Paint()..shader = stage)
        ..drawImageRect(
          blank,
          area,
          const ui.Rect.fromLTWH(0, 0, 8, 8),
          ui.Paint()
            ..filterQuality = ui.FilterQuality.medium
            ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2, tileMode: ui.TileMode.clamp),
        );
      final picture = flat.endRecording();
      final builder = ui.SceneBuilder()..addPicture(ui.Offset.zero, picture);
      if (_backdrop case final program?) {
        final glass = program.fragmentShader();
        shaders.add(glass);
        builder
          ..pushClipRect(area)
          ..pushBackdropFilter(ui.ImageFilter.shader(glass))
          ..pop()
          ..pop();
      }
      final scene = builder.build();
      (await scene.toImage(size, size)).dispose();
      scene.dispose();
      picture.dispose();
    } catch (_) {
      // Only a head start: without it the first use prepares them.
    } finally {
      blank?.dispose();
      for (final shader in shaders) {
        shader.dispose();
      }
    }
  }

  static Future<ui.FragmentProgram> _program(String name) async {
    try {
      return await ui.FragmentProgram.fromAsset('packages/meltglass/shaders/$name.frag');
    } catch (_) {
      // The package's own tests see its assets without the prefix.
      return ui.FragmentProgram.fromAsset('shaders/$name.frag');
    }
  }
}

/// Internal access to the loaded programs.
abstract final class MeltPrograms {
  /// Turns true once the shaders can be used.
  static ValueListenable<bool> get ready => Meltglass._ready;

  /// The refracting shader, once loaded.
  static ui.FragmentProgram? get backdrop => Meltglass._backdrop;

  /// The shader that draws without a backdrop, once loaded.
  static ui.FragmentProgram? get lite => Meltglass._lite;

  /// The shader that bends a given picture, once loaded.
  static ui.FragmentProgram? get picture => Meltglass._picture;

  /// The shader that leans a page and carries the next one in, once loaded.
  static ui.FragmentProgram? get stage => Meltglass._stage;
}
