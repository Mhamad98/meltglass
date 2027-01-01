#version 460 core
precision highp float;

// The same glass without reading what is behind it, for renderers that have no
// shader image filters (web, Skia).
#include <flutter/runtime_effect.glsl>
#include "glass_core.glsl"

out vec4 fragColor;

void main() {
  vec2 p = (FlutterFragCoord().xy - uMap.xy) / uMap.z;
  float d = scene(p);
  float px = uForm.w;
  float shadow = d > -px ? shadowAt(p) : 0.0;
  if (d > px) {
    fragColor = vec4(0.0, 0.0, 0.0, shadow) * uShadow.w;
    return;
  }
  float depth = max(-d, 0.0);
  float edge = clamp(1.0 - depth / max(uOptics.y, 0.001), 0.0, 1.0);
  vec2 n = edge > 0.0 ? outward(p) : vec2(0.0);
  vec4 glass = finish(vec4(0.0), p, depth, edge, n, vec4(0.0));
  float cover = clamp(0.5 - d / px, 0.0, 1.0);
  fragColor = (glass * cover + vec4(0.0, 0.0, 0.0, shadow) * (1.0 - cover)) * uShadow.w;
}
