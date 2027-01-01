#version 460 core
precision highp float;

// A sheet of blown glass: canes of colour, pulled and folded while molten.
// Drawn once into a picture (see lib/src/art.dart), so it may take its time.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uShape;   // seed, canes across the sheet, twist, angle
uniform vec4 uCalm;    // two quiet sheets: where each lies (angle), where it starts
uniform vec4 uColors[7]; // five canes, then the two sheets

out vec4 fragColor;

// Hashes without sin(), so that every GPU blows the same piece of glass.
float hash2(vec2 p) {
  vec3 q = fract(vec3(p.xyx + uShape.x * 1.37) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float hash(float n) { return hash2(vec2(n, 17.0)); }

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
             mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y) * 2.0 - 1.0;
}

vec3 paint(float n) {
  // The first colours of a batch are poured most, the last is only an accent.
  float k = hash(n);
  if (k < 0.30) return uColors[0].rgb;
  if (k < 0.54) return uColors[1].rgb;
  if (k < 0.74) return uColors[2].rgb;
  if (k < 0.90) return uColors[3].rgb;
  return uColors[4].rgb;
}

// The molten flow: a field that runs along the canes and is folded over itself.
vec2 flow(vec2 p, float seed) {
  float t = uShape.z;
  p += t * 0.42 * vec2(noise(p * 0.9 + seed), noise(p * 0.9 + seed + 19.0));
  p += t * 0.16 * vec2(noise(p * 2.1 + seed + 7.0), noise(p * 2.1 + seed + 31.0));
  return p;
}

// One bundle of canes. Each is a rod: dark where it turns away, wet where it
// faces the light.
vec3 bundle(vec2 p, float seed, float angle, float count) {
  vec2 q = flow(p, seed);
  float c = cos(angle);
  float s = sin(angle);
  float v = (q.x * c + q.y * s) * count;
  v += 0.55 * sin(v * 1.3 + seed) + 0.3 * sin(v * 2.9 + seed * 2.0);
  float n = floor(v);
  float f = v - n;
  vec3 a = paint(n + seed * 13.0);
  // Some rods carry a thin thread of the next colour.
  float thread = step(0.62, hash(n + seed * 5.0)) * (1.0 - smoothstep(0.03, 0.045, abs(f - 0.68)));
  a = mix(a, paint(n + seed * 13.0 + 2.0), thread);
  float side = 2.0 * f - 1.0;
  float round = sqrt(max(1.0 - side * side, 0.0));
  vec3 deep = pow(a, vec3(1.7)) * 0.8 + uColors[5].rgb * 0.10;
  vec3 col = mix(deep, a, smoothstep(0.0, 0.75, round));
  float along = noise(vec2(n * 1.7, (q.y * c - q.x * s) * 1.3) + seed);
  col = mix(col, a * 1.12 + 0.05, smoothstep(0.1, 0.9, along) * 0.5);
  float wet = (1.0 - smoothstep(0.0, 0.10, abs(f - 0.27 - 0.05 * along))) * smoothstep(-0.25, 0.7, along);
  return col + wet * 0.55;
}

// Lays a sheet over what is there, with a thick lit edge and a shadow under it.
vec3 sheet(vec3 under, vec3 over, float d, float soft) {
  under = mix(under, under * uColors[5].rgb, 0.6 * exp(-max(-d, 0.0) / soft));
  if (d < 0.0) return under;
  float lip = exp(-d / 0.008);
  float off = (d - 0.024) / 0.0065;
  float roll = exp(-off * off);
  over = mix(over, over * over * 0.7, lip * 0.7);
  return over + roll * 0.38;
}

vec3 quiet(vec3 under, vec2 p, vec2 h, vec2 calm, vec3 color) {
  if (calm.y > 0.9) return under;
  vec2 dir = vec2(cos(calm.x), sin(calm.x));
  float along = dot(p, vec2(-dir.y, dir.x));
  // The edge only ever wanders outwards, and its highlight stays outside too, so
  // nothing but the calm colour lies behind words that start where it starts.
  float wave = 0.036 + 0.042 * (1.0 + noise(vec2(along * 3.0, 2.0)))
                     + 0.011 * (1.0 + noise(vec2(along * 7.0, 5.0)));
  vec2 span = uSize / max(uSize.x, uSize.y);
  float d = (dot(h, dir) - calm.y) * dot(span, abs(dir)) + wave;
  return sheet(under, color * (1.0 + 0.14 * noise(p * 2.2 + 40.0)), d, 0.03);
}

vec3 glass(vec2 px) {
  float unit = max(uSize.x, uSize.y);
  vec2 p = px / unit;
  float seed = uShape.x;
  float count = uShape.y;
  float angle = uShape.w;

  vec3 col = bundle(p, seed, angle, count);
  vec2 w = flow(p * 1.15 + 3.0, seed + 5.0) - 3.0;
  float d = (w.x * sin(angle) * 0.9 - w.y * cos(angle) * 0.5) * 1.1 + 0.10 * noise(p * 1.7 + seed * 2.0) + 0.06;
  col = sheet(col, bundle(p, seed + 2.0, angle + 0.95, count * 0.8), d, 0.018);
  float e = noise(p * 1.25 + seed * 4.0 + 9.0) * 0.5 - 0.10 + 0.05 * noise(p * 3.0 + seed);
  col = sheet(col, bundle(p, seed + 4.0, angle - 0.6, count * 0.62), e * 0.55, 0.016);

  // The quiet sheets are where words lie.
  col = quiet(col, p, px / uSize - 0.5, uCalm.xy, uColors[5].rgb);
  return quiet(col, p, px / uSize - 0.5, uCalm.zw, uColors[6].rgb);
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec3 col = vec3(0.0);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    vec2 spot = vec2(mod(k * 2.0 + floor(k / 2.0), 4.0), k) * 0.25 - 0.375;
    col += min(glass(px + spot), vec3(1.0));
  }
  col *= 0.25;
  float grain = fract(sin(dot(px, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  fragColor = vec4(clamp(col + grain * 0.022, 0.0, 1.0), 1.0);
}
