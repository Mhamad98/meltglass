#version 460 core
precision highp float;

// A page that leans in towards a point, and a wave of light that carries the
// next page in behind it.
//
// Lengths are logical pixels from the stage's top-left corner. The uniform order
// is mirrored by `_StageLayer._paint` in lib/src/engine/stage.dart.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uLean;      // point (xy), pull, reach
uniform vec4 uMist;      // haze of the lean, blur of the lens, seconds, lobes of the front
uniform vec4 uFront;     // origin (xy), radius, strength
uniform vec4 uLens;      // half width, push, colour split, unevenness
uniform vec4 uGlow;      // reach ahead, reach behind, amount, one device pixel
uniform vec4 uRim;       // amount, radius it has faded to, width, corner radius
uniform vec4 uColors[4];
uniform sampler2D uOld;      // the page ahead of the front, which leans
uniform sampler2D uOldSoft;
uniform sampler2D uNew;      // the page behind it
uniform sampler2D uNewSoft;
uniform sampler2D uOldTone;  // how light each page is around a place
uniform sampler2D uNewTone;

out vec4 fragColor;

vec2 at(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.0), vec2(1.0));
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  uv.y = 1.0 - uv.y;
#endif
  return uv;
}

// Each page comes sharp and softened. Small blurs fade between the two, larger
// ones gather a ring of readings from the soft one.
vec3 oldPage(vec2 p, vec2 split, float blur) {
  vec3 soft = texture(uOldSoft, at(p)).rgb;
  if (blur > 3.0) {
    for (int i = 0; i < 8; i++) {
      float a = float(i) * 2.39996;
      soft += texture(uOldSoft, at(p + vec2(cos(a), sin(a)) * blur * sqrt((float(i) + 1.0) / 8.0))).rgb;
    }
    soft /= 9.0;
  }
  float k = smoothstep(0.0, 4.0, blur);
  if (k >= 1.0) return soft;
  vec3 sharp = vec3(texture(uOld, at(p - split)).r, texture(uOld, at(p)).g,
                    texture(uOld, at(p + split)).b);
  return mix(sharp, soft, k);
}

vec3 newPage(vec2 p, vec2 split, float blur) {
  vec3 soft = texture(uNewSoft, at(p)).rgb;
  if (blur > 3.0) {
    for (int i = 0; i < 8; i++) {
      float a = float(i) * 2.39996;
      soft += texture(uNewSoft, at(p + vec2(cos(a), sin(a)) * blur * sqrt((float(i) + 1.0) / 8.0))).rgb;
    }
    soft /= 9.0;
  }
  float k = smoothstep(0.0, 4.0, blur);
  if (k >= 1.0) return soft;
  vec3 sharp = vec3(texture(uNew, at(p - split)).r, texture(uNew, at(p)).g,
                    texture(uNew, at(p + split)).b);
  return mix(sharp, soft, k);
}

// Four colours in a ring, each run into the next.
vec3 hue(float t) {
  float f = fract(t) * 4.0;
  float k = smoothstep(0.0, 1.0, fract(f));
  if (f < 1.0) return mix(uColors[0].rgb, uColors[1].rgb, k);
  if (f < 2.0) return mix(uColors[1].rgb, uColors[2].rgb, k);
  if (f < 3.0) return mix(uColors[2].rgb, uColors[3].rgb, k);
  return mix(uColors[3].rgb, uColors[0].rgb, k);
}

// Colour as light on a dark page and as ink on a light one.
vec3 shine(vec3 c, vec3 color, float a, float paper) {
  vec3 lit = 1.0 - (1.0 - c) * (1.0 - color * a);
  vec3 inked = mix(c, mix(c * color, color, 0.55), a * 0.6);
  return mix(lit, inked, paper);
}

void main() {
  vec2 p = FlutterFragCoord().xy;

  // The lean: near the point every place is read further out, so the page is
  // drawn in towards it. The point itself stays where it is.
  vec2 d = p - uLean.xy;
  float dist = length(d);
  float near = exp(-dist / uLean.w);
  vec2 leaned = d * uLean.z * near;
  float haze = uMist.x * near * near * smoothstep(0.18 * uLean.w, 0.75 * uLean.w, dist);

  // The front.
  vec2 w = p - uFront.xy;
  float r = length(w);
  vec2 dir = w / max(r, 0.001);
  float a = atan(w.y, w.x);
  float t = uMist.z;
  float lobes = uMist.w;
  float s = r - uFront.z -
            uLens.w * (sin(a * 3.0 * lobes + t * 2.1) * 0.6 + sin(a * 5.0 * lobes - t * 1.6 + 1.3) * 0.4);

  float x = s / uLens.x;
  float bell = exp(-x * x);
  float live = uFront.w;
  // A travelling lens: what lies ahead is pushed on, what lies behind is held back.
  vec2 push = dir * (x * 2.2 + 0.55) * bell * uLens.y * live;
  vec2 split = dir * bell * uLens.z * live;
  float blur = live * uMist.y * (s > 0.0 ? exp(-s / (uLens.x * 0.9)) : exp(s / (uLens.x * 1.7)));

  float ahead = smoothstep(-5.0, 5.0, s);
  vec3 c = vec3(0.0);
  if (ahead > 0.0) c += oldPage(p + leaned - push, split, haze + blur) * ahead;
  if (ahead < 1.0) c += newPage(p - push, split, blur) * (1.0 - ahead);

  if (live > 0.001 || uRim.x > 0.001) {
    // Read from far around, so that the words on a page do not count as its colour.
    vec3 under = mix(texture(uNewTone, at(p)).rgb, texture(uOldTone, at(p)).rgb, ahead);
    float paper = smoothstep(0.25, 0.8, dot(under, vec3(0.299, 0.587, 0.114)));

    vec3 color = hue(a / 6.2831853 * max(lobes, 1.0) + s / 900.0 + t * 0.07);
    float glow = s > 0.0 ? exp(-2.6 * s / uGlow.x) : exp(2.4 * s / min(uGlow.y, 30.0 + 0.62 * r));
    c = shine(c, color, glow * uGlow.z * live, paper);

    // The lens catches light along its crest, most where it faces up and left.
    float facing = 0.5 + 0.5 * dot(dir, normalize(vec2(-0.45, -0.9)));
    float crest = exp(-pow((s + 1.5) / 2.2, 2.0));
    c += vec3(crest * live * mix(0.25, 0.85, facing * facing));
    c *= 1.0 - 0.10 * live * exp(-pow((s - 14.0) / 16.0, 2.0)) * paper;

    if (uRim.x > 0.001) {
      // Where the front has passed, its colour stays on the edges for a while.
      vec2 q = abs(p - uSize * 0.5) - uSize * 0.5 + uRim.w;
      float edge = -(min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - uRim.w);
      vec2 m = (p - uSize * 0.5) / uSize;
      float turn = atan(m.y, m.x);
      float uneven = 1.0 + 0.45 * sin(turn * 3.0 + t * 0.9) + 0.35 * sin(turn * 7.0 - t * 1.3 + 2.0);
      float seen = smoothstep(0.0, 90.0, -s) * smoothstep(uRim.y - 110.0, uRim.y + 110.0, r) * uRim.x;
      float wide = exp(-max(edge, 0.0) / (uRim.z * uneven));
      vec3 tint = hue(turn / 6.2831853 + t * 0.09);
      c = shine(c, tint, wide * seen, paper);
      float line = 1.0 - smoothstep(0.8, 0.8 + 2.0 * uGlow.w + 0.8, abs(edge - 1.0));
      c = mix(c, mix(vec3(1.0), tint, paper), line * seen * 0.7);
    }
  }
  fragColor = vec4(c, 1.0);
}
