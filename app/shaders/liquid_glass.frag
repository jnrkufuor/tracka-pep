// Liquid glass (Stage 7f, refined): a small piece of clear, polished glass.
//
//   The middle is clear and crisp: what's behind shows through unchanged.
//   A thin curved bevel runs round the edge. Like the rim of a thick lens it
//   magnifies a little, bending what's behind toward the middle, and the
//   colours split very slightly right at the edge.
//   Light comes from the top left: a fine, sharp highlight on that part of
//   the rim only (no glowing border), and a faint internal reflection on the
//   opposite edge.
//   Thickness: the inside of the bottom edge is a touch darker, the top a
//   touch lighter, so it reads as a solid piece, not a flat disc.
//   The rim picks up the colours behind it (environmental reflection).
//   Pressed: it bends a little more and the highlight brightens and swings,
//   like glass catching the light as you push it.
//
// Handbook chapter 09, exercises 56 and 59. Concept: a FRAGMENT SHADER used
// as a BACKDROP filter; its input is whatever is already drawn behind.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision mediump float;

uniform vec2 uSize;      // 0-1  set by the engine: the input image's size
uniform vec4 uRect;      // 2-5  the glass on screen, in pixels (x, y, w, h)
uniform float uRadius;   // 6    corner radius, in pixels
uniform float uDepth;    // 7    how strongly the bevel bends (0-1)
uniform float uTint;     // 8    how much white it adds (0-1), very little
uniform float uPress;    // 9    0 at rest, 1 held down
uniform float uDpr;      // 10   pixels per point, so lines stay hairline

uniform sampler2D uTexture; // set by the engine: what's behind

out vec4 fragColor;

// Distance to a rounded rectangle's edge (negative inside).
float roundedBox(vec2 p, vec2 hs, float r) {
  vec2 q = abs(p) - hs + vec2(r);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 sampleAt(vec2 px) {
  vec2 uv = px / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTexture, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  // The engine may hand us the whole screen or just the glass's area.
  bool local = abs(uSize.x - uRect.z) < 2.0 && abs(uSize.y - uRect.w) < 2.0;
  vec2 origin = local ? vec2(0.0) : uRect.xy;
  vec2 hs = uRect.zw * 0.5;
  vec2 centre = origin + hs;
  vec2 p = frag - centre;
  float r = min(uRadius, min(hs.x, hs.y));
  float d = roundedBox(p, hs, r);
  float inside = -d;

  // The surface's outward direction (from the shape's own slope).
  float e = 1.0;
  vec2 n = vec2(roundedBox(p + vec2(e, 0.0), hs, r) - roundedBox(p - vec2(e, 0.0), hs, r),
                roundedBox(p + vec2(0.0, e), hs, r) - roundedBox(p - vec2(0.0, e), hs, r));
  n = n / max(length(n), 1e-4);

  // The bevel: 0 in the clear middle, 1 right at the edge, curved like a
  // lens profile (steepest at the very rim).
  float bezel = max(min(hs.x, hs.y) * 0.30, 2.0 * uDpr);
  float t = clamp(1.0 - inside / bezel, 0.0, 1.0);
  float lens = t * t * t;

  // Refraction: near the rim, read from a little further in (magnifies).
  float pull = lens * bezel * 0.55 * uDepth * (1.0 + 0.30 * uPress);
  vec2 off = -n * pull;
  vec3 col;
  col.r = sampleAt(frag + off * 1.06).r;
  col.g = sampleAt(frag + off).g;
  col.b = sampleAt(frag + off * 0.94).b;

  // Only the bevel softens a touch (glass edges scatter light); the middle
  // stays sharp.
  if (t > 0.0) {
    float s = (0.6 + 1.2 * t) * uDpr;
    vec2 tg = vec2(-n.y, n.x) * s;
    vec3 soft = (sampleAt(frag + off + tg) + sampleAt(frag + off - tg)) * 0.5;
    col = mix(col, soft, 0.5 * t);
  }

  // Environmental reflection: the rim takes on the colours behind it.
  vec3 env = (sampleAt(centre + vec2(hs.x, 0.0)) + sampleAt(centre - vec2(hs.x, 0.0)) +
              sampleAt(centre + vec2(0.0, hs.y)) + sampleAt(centre - vec2(0.0, hs.y))) * 0.25;
  col = mix(col, env * 1.15, 0.10 * lens);

  // Thickness: a little lighter inside the top edge, a little darker inside
  // the bottom edge.
  col *= 1.0 + 0.07 * t * clamp(-n.y, 0.0, 1.0) - 0.10 * t * clamp(n.y, 0.0, 1.0);

  // A hint of white so it reads as glass over dark backgrounds too.
  col += vec3(uTint * 0.06);

  // Light from the top left; it swings a little when pressed.
  vec2 light = normalize(vec2(-0.50 + 0.15 * uPress, -0.86));
  float facing = max(dot(n, light), 0.0);
  float back = max(dot(n, -light), 0.0);
  // A hairline right on the edge, sharp, only where it faces the light.
  float line = exp(-pow((inside - 0.6 * uDpr) / (0.55 * uDpr), 2.0));
  // A faint hairline all round defines the shape; the lit part is brighter.
  col += vec3(line * (0.14 + pow(facing, 5.0) * (0.70 + 0.20 * uPress)));
  // A soft sheen just inside the lit edge.
  col += vec3(0.14 * pow(facing, 3.0) * t * t);
  // The faint internal reflection on the far edge, a little way in.
  float inner = exp(-pow((inside - 2.2 * uDpr) / (1.2 * uDpr), 2.0));
  col += vec3(0.14 * inner * pow(back, 6.0));
  // The shadowed edge: barely darker, never a black outline.
  col *= 1.0 - 0.12 * line * pow(back, 3.0);

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
