// Shared by glass_backdrop.frag, glass_picture.frag and glass_lite.frag.
//
// Every length is in logical pixels, measured from the top-left corner of the
// surface. The uniform order is mirrored by `_writeUniforms` in
// lib/src/engine/surface.dart: change both together.

uniform vec2 uSize;      // the filtered area, or the surface's box for a picture
uniform vec4 uMap;       // surface origin (xy) in fragment space, scale, unused
uniform vec4 uBody;      // centre, half size
uniform vec4 uForm;      // corner radius, melt softness, droplet count, one device pixel
uniform vec4 uDrops[7];  // centre, half size
uniform vec4 uOptics;    // bend, bevel, colour split, zoom
uniform vec4 uTint;      // straight rgba
uniform vec4 uLight;     // rim, sheen, shade, mirror
uniform vec4 uPress;     // centre, radius, amount
uniform vec4 uShadow;    // drop, softness, strength, opacity of the whole surface
uniform vec4 uMore;      // largest corner radius of a drop, 1 if drops have tints of their own,
                         // half of the thickest shape
uniform vec4 uTints[7];  // straight rgba of each drop

float roundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Two distance fields flowing into one: k is how far apart they start to feel
// each other.
float melt(float a, float b, float k) {
  float h = max(k - abs(a - b), 0.0) / k;
  return min(a, b) - h * h * k * 0.25;
}

float scene(vec2 p) {
  float d = roundBox(p - uBody.xy, uBody.zw, uForm.x);
  float k = max(uForm.y, 0.001);
  for (int i = 0; i < 7; i++) {
    if (float(i) < uForm.z) {
      vec4 o = uDrops[i];
      d = melt(d, roundBox(p - o.xy, o.zw, min(min(o.z, o.w), uMore.x)), k);
    }
  }
  return d;
}

vec2 outward(vec2 p) {
  const float e = 0.5;
  vec2 g = vec2(scene(p + vec2(e, 0.0)) - scene(p - vec2(e, 0.0)),
                scene(p + vec2(0.0, e)) - scene(p - vec2(0.0, e)));
  return g / max(length(g), 0.0001);
}

float shadowAt(vec2 p) {
  float s = scene(p - vec2(0.0, uShadow.x));
  float soft = max(uShadow.y, 0.001);
  float a = 1.0 - smoothstep(-soft, soft * 1.8, s);
  return a * a * uShadow.z;
}

// Premultiplied "over".
vec4 lay(vec4 base, vec3 color, float a) {
  return vec4(color * a, a) + base * (1.0 - a);
}

// How far p is from the middle line of a pill.
float fromCore(vec2 p, vec2 centre, vec2 b, float r) {
  return length(max(abs(p - centre) - b + r, 0.0));
}

// A drop that is nearly gone has no say in the colour around it.
float say(float thick) {
  return smoothstep(0.05, 0.6, thick / max(uMore.z, 0.001));
}

// Where two colours of glass have flowed together they run into each other.
vec4 tintAt(vec2 p) {
  if (uMore.y < 0.5) return uTint;
  float soft = max(uMore.z * 0.14, 1.0);
  float w = exp(-fromCore(p, uBody.xy, uBody.zw, uForm.x) / soft) *
                say(min(uBody.z, uBody.w)) + 0.000001;
  vec4 sum = vec4(uTint.rgb * uTint.a, uTint.a) * w;
  for (int i = 0; i < 7; i++) {
    if (float(i) < uForm.z) {
      vec4 o = uDrops[i];
      vec4 t = uTints[i];
      float v = exp(-fromCore(p, o.xy, o.zw, min(min(o.z, o.w), uMore.x)) / soft) *
                say(min(o.z, o.w));
      sum += vec4(t.rgb * t.a, t.a) * v;
      w += v;
    }
  }
  sum /= w;
  return vec4(sum.rgb / max(sum.a, 0.001), sum.a);
}

// Everything that is drawn on the glass rather than seen through it.
// `edge` is 1 at the rim and 0 where the glass is flat. `mirror` is what the rim
// reflects, and how much of it.
vec4 finish(vec4 c, vec2 p, float depth, float edge, vec2 n, vec4 mirror) {
  vec4 tint = tintAt(p);
  c = lay(c, tint.rgb, tint.a);

  // The body darkens as it curves away, more at the bottom.
  float curve = edge * edge;
  c = lay(c, tint.rgb * 0.25, uLight.z * curve * (0.55 + 0.45 * n.y));
  c = lay(c, mirror.rgb, mirror.a);
  // Light caught under the top edge.
  c = lay(c, vec3(1.0), uLight.y * curve * max(-n.y, 0.0));

  // A press lights the glass from inside, where it landed.
  vec2 q = (p - uPress.xy) / max(uPress.z, 0.001);
  float apart2 = dot(q, q);
  c = lay(c, vec3(1.0), uPress.w * exp(-apart2 * 2.2));

  // The specular line: bright towards the light, a fainter answer opposite it.
  float facing = dot(n, normalize(vec2(-0.45, -0.9)));
  float shine = mix(0.22, 1.0, pow(abs(facing), 1.6)) * (facing > 0.0 ? 1.0 : 0.62);
  float line = 1.0 - smoothstep(0.35, 1.35 + uForm.w, depth);
  // The edge catches the light of a press too, further out than the body.
  float caught = uPress.w * exp(-apart2 * 0.7);
  return lay(c, vec3(1.0), min(uLight.x * shine + caught * 1.5, 1.0) * line);
}
