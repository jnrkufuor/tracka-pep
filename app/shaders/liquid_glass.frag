// Liquid glass (Stage 7f): what's behind a glass button, bent like a thick
// lens. Near the rim the picture is pulled toward the middle (refraction),
// the colours split very slightly (dispersion), it's softened a little, and
// a lit edge runs round the top-left. In the middle it's almost clear.
//
// Handbook chapter 09, exercise 56. Concept: a FRAGMENT SHADER runs once for
// every pixel on the GPU; this one is used as a BACKDROP filter, so its
// input image is whatever is already drawn behind the button.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision mediump float;

uniform vec2 uSize;      // 0-1  set by the engine: the input image's size
uniform vec4 uRect;      // 2-5  the button on screen, in pixels (x, y, w, h)
uniform float uRadius;   // 6    corner radius, in pixels
uniform float uDepth;    // 7    how strongly it bends (0-1)
uniform float uTint;     // 8    how much white it adds (0-1)

uniform sampler2D uTexture; // set by the engine: what's behind

out vec4 fragColor;

// Distance to a rounded rectangle's edge (negative inside).
float roundedBox(vec2 p, vec2 hs, float r) {
  vec2 q = abs(p) - hs + vec2(r);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 sampleAt(vec2 px) {
  vec2 uv = px / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTexture, clamp(uv, vec2(0.0), vec2(1.0)));
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  // The engine may hand us the whole screen or just the button's area.
  bool local = abs(uSize.x - uRect.z) < 2.0 && abs(uSize.y - uRect.w) < 2.0;
  vec2 origin = local ? vec2(0.0) : uRect.xy;
  vec2 hs = uRect.zw * 0.5;
  vec2 p = frag - origin - hs;              // from the button's middle
  float r = min(uRadius, min(hs.x, hs.y));
  float d = roundedBox(p, hs, r);           // < 0 inside
  float inside = -d;
  float bezel = max(min(hs.x, hs.y) * 0.35, 1.0);
  float band = smoothstep(0.0, 1.0, clamp(1.0 - inside / bezel, 0.0, 1.0));  // 1 at the rim, 0 in the middle
  float bend = band * uDepth;

  // Pull toward the middle near the rim: the lens magnifies the edge.
  vec2 dir = p / max(hs, vec2(1.0));
  vec2 base = origin + hs;
  float k = 0.16 * bend;
  vec2 offR = p * (1.0 - k * 1.06);
  vec2 offG = p * (1.0 - k);
  vec2 offB = p * (1.0 - k * 0.94);

  // A small soft blur (a cross of samples), wider at the rim.
  float s = 1.5 + 3.0 * band;
  vec3 col = vec3(0.0);
  col.r = sampleAt(base + offR).r;
  col.g = sampleAt(base + offG).g;
  col.b = sampleAt(base + offB).b;
  vec3 soft = sampleAt(base + offG + vec2(s, 0.0)).rgb + sampleAt(base + offG - vec2(s, 0.0)).rgb
            + sampleAt(base + offG + vec2(0.0, s)).rgb + sampleAt(base + offG - vec2(0.0, s)).rgb;
  col = mix(col, soft * 0.25, 0.55);

  // A little brighter, a hint of white, like real glass.
  col = col * (1.04 + 0.06 * band) + vec3(uTint * 0.10);

  // The lit edge: a thin bright line, strongest at the top-left.
  float rim = smoothstep(2.2, 0.0, abs(d + 1.0));
  vec2 n = normalize(dir + vec2(1e-4));
  float light = pow(max(dot(n, normalize(vec2(-0.55, -0.85))), 0.0), 2.0);
  float shadeLine = pow(max(dot(n, normalize(vec2(0.55, 0.85))), 0.0), 2.0);
  col += vec3(rim * (0.55 * light + 0.12));
  col -= vec3(rim * 0.10 * shadeLine);
  // An inner glow along the top, fading down.
  col += vec3(0.06 * band * clamp(-dir.y, 0.0, 1.0));

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
