// Shared by glass_backdrop.frag and glass_picture.frag, which differ only in
// where `backdrop(p)` finds what lies behind the glass.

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

  // The rim is the side of a dome: flat in the middle, steep at the very edge.
  float slope = 1.0 - sqrt(max(1.0 - edge * edge, 0.0));
  vec2 bend = -n * uOptics.x * slope;
  vec2 seen = uBody.xy + (p - uBody.xy) / max(uOptics.w, 0.001);

  vec3 c;
  float split = uOptics.z * slope;
  if (split > 0.004) {
    c = vec3(backdrop(seen + bend * (1.0 - split)).r,
             backdrop(seen + bend).g,
             backdrop(seen + bend * (1.0 + split)).b);
  } else {
    c = backdrop(seen + bend);
  }

  // Seen at a slant, the rim takes on the colours around the glass. Softly: a sharp
  // reflection on a round rim is a fan of streaks.
  vec4 mirror = vec4(0.0);
  float steep = uLight.w > 0.0 ? clamp(1.0 - depth / clamp(uOptics.y, 0.001, 9.0), 0.0, 1.0) : 0.0;
  if (steep > 0.02) {
    vec2 along = vec2(-n.y, n.x) * 9.0;
    vec2 near = p + n * (depth + 4.0);
    vec2 far = near + n * 11.0;
    vec3 around = backdrop(near) * 0.2 + backdrop(far) * 0.16 +
                  (backdrop(near + along) + backdrop(near - along)) * 0.17 +
                  (backdrop(far + along * 2.0) + backdrop(far - along * 2.0)) * 0.15;
    mirror = vec4(around, uLight.w * steep * steep);
  }

  vec4 glass = finish(vec4(c, 1.0), p, depth, edge, n, mirror);
  float cover = clamp(0.5 - d / px, 0.0, 1.0);
  fragColor = (glass * cover + vec4(0.0, 0.0, 0.0, shadow) * (1.0 - cover)) * uShadow.w;
}
