#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>
#include "glass_core.glsl"

uniform sampler2D uBackdrop;

out vec4 fragColor;

// The engine binds the backdrop with nearest sampling on current stable
// releases, which makes bent edges crawl, so the filtering is done here.
vec3 backdrop(vec2 p) {
  vec2 px = clamp(p * uMap.z + uMap.xy, vec2(0.5), uSize - 0.5) - 0.5;
  vec2 f = fract(px);
  vec2 a = (floor(px) + 0.5) / uSize;
  vec2 s = 1.0 / uSize;
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  // Before Flutter 3.46 the GLES backdrop is stored bottom-up.
  a.y = 1.0 - a.y;
  s.y = -s.y;
#endif
  vec3 top = mix(texture(uBackdrop, a).rgb, texture(uBackdrop, a + vec2(s.x, 0.0)).rgb, f.x);
  vec3 low = mix(texture(uBackdrop, a + vec2(0.0, s.y)).rgb, texture(uBackdrop, a + s).rgb, f.x);
  return mix(top, low, f.y);
}

#include "glass_bent.glsl"
