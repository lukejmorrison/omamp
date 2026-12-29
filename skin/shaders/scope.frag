#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// Two beams of the wave, and the same wave bent round into a figure in the middle.
float trace(float x, float y, float high, float shift, float flip, float w) {
  float a = 0.94 * x + shift, e = 0.004, wide = dots.x / dots.y;
  float f = high * flip * wave(a), slope = high * (wave(a + e) - wave(a - e)) / (2.0 * e) * 0.94 / wide;
  float d = (y - f) / sqrt(1.0 + slope * slope);
  return line(d, w) + 0.09 * exp(-abs(d) * dots.y * 0.22);
}
void main() {
  vec2 P = (qt_TexCoord0 - 0.5) * dots / dots.y, px = floor(qt_TexCoord0 * dots);
  float dot1 = 1.0 / dots.y, x = qt_TexCoord0.x, fade = smoothstep(0.0, 0.05, x) * smoothstep(1.0, 0.95, x);
  // The glass the tube has printed on it.
  vec2 mid_ = floor(dots / 2.0), g = px - mid_, step_ = vec2(max(8.0, floor(dots.y / 8.0)));
  float grid = 0.0;
  if (mod(g.x, step_.x) == 0.0 && mod(px.y, 3.0) == 0.0 || mod(g.y, step_.y) == 0.0 && mod(px.x, 3.0) == 0.0) grid = 0.2;
  if (g.x == 0.0 || g.y == 0.0) grid = max(grid, 0.17);
  if (g.y >= -2.0 && g.y <= 2.0 && mod(g.x, floor(step_.x / 4.0)) == 0.0 || g.x >= -2.0 && g.x <= 2.0 && mod(g.y, floor(step_.y / 4.0)) == 0.0) grid = 0.3;
  vec4 c = lit(bar(0.25), grid);
  float high = 0.27 + 0.10 * kick;
  c = brighter(c, lit(bar(0.45 + 0.4 * sin(time * 0.3 + x * 4.0)), fade * 0.72 * trace(x, P.y, high * 0.8, 0.05, -1.0, 0.9 * dot1)));
  c = brighter(c, lit(beam(abs(x - 0.5) * 1.4), fade * (1.15 + 0.3 * kick) * trace(x, P.y, high, 0.0, 1.0, 1.1 * dot1)));
  // The figure: 3 against 2, its edge shaken by the wave.
  float near = 1e3, where_ = 0.0, R = 0.27 + 0.10 * kick + 0.05 * bass;
  if (length(P) < R * 1.9) {
    vec2 last = vec2(0.0);
    for (int i = 0; i <= 96; i++) {
      float u = float(i) / 96.0, t = u * 6.28318, swell = R * (1.0 + 0.30 * wave(abs(2.0 * u - 1.0)) + 0.16 * snare * sin(t * 24.0));
      vec2 q = vec2(sin(3.0 * t + spin * 0.9), sin(2.0 * t + spin * 0.35)) * swell;
      if (i > 0) { vec2 ab = q - last, ap = P - last; float d = length(ap - ab * clamp(dot(ap, ab) / max(dot(ab, ab), 1e-7), 0.0, 1.0)); if (d < near) { near = d; where_ = u; } }
      last = q;
    }
    c = brighter(c, lit(bar(0.5 + 0.5 * sin(where_ * 12.566 + time)), (0.85 + 0.5 * kick) * line(near, 0.9 * dot1) + 0.12 * exp(-near * dots.y * 0.25)));
  }
  c = brighter(c, lit(cap(), 0.5 * exp(-ring * 6.0) * line(length(P) - R - ring * 2.6, 0.7 * dot1)));
  vec4 old = was((P * exp(-dt * 0.12)) * dots.y / dots + 0.5, 0.2);
  show(over(c, old));
}
