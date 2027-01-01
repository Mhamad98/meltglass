#version 460 core
precision highp float;

// Bends a picture it is given, for renderers that cannot read the screen.
#include <flutter/runtime_effect.glsl>
#include "glass_core.glsl"

uniform sampler2D uBackdrop;

out vec4 fragColor;

// Here uSize is the surface's box, which the picture covers.
vec3 backdrop(vec2 p) {
  return texture(uBackdrop, clamp(p / uSize, 0.0, 1.0)).rgb;
}

#include "glass_bent.glsl"
