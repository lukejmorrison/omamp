#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// Bars on a floor that shines. Whole dots only, so every edge is sharp.
void main() {
  vec2 px = floor(qt_TexCoord0 * dots);
  float wide = dots.x < 130.0 ? 2.0 : 4.0, slot = wide + 2.0, n = floor((dots.x - 2.0) / slot), lead = floor((dots.x - n * slot + 2.0) / 2.0 / 2.0) * 2.0;
  float ground_ = floor(dots.y * 0.76 / 4.0) * 4.0, tall = ground_ - 3.0;
  float i = floor((px.x - lead) / slot), in_ = px.x - lead - i * slot, t = (i + 0.5) / n;
  bool bar_ = i >= 0.0 && i < n && in_ < wide;
  float h = max(1.0, pow(band(t), 1.15) * tall), top = max(h, pow(peak(t), 1.15) * tall);
  vec4 c = vec4(0.0);
  float up = ground_ - 1.0 - px.y;
  vec2 K = vec2((qt_TexCoord0.x - 0.5) * dots.x, up) / dots.y;
  if (up >= 0.0) {
    if (bar_) {
      float full = clamp(h - up, 0.0, 1.0);
      c = lit(bar(up / tall), full * (0.8 + 0.2 * up / h + 0.25 * step(h - 2.5, up)));
      float d = up - floor(top) - 1.0;
      if (d >= 0.0 && d < 1.0) c = brighter(c, lit(cap(), 1.15));
    }
    // A bloom out of the floor with each kick, and its edge running outward.
    float r = length(K);
    c = brighter(c, lit(bar(0.35), kick * 0.34 * exp(-r * r * 5.0)));
    c = brighter(c, lit(bar(0.6), 0.35 * exp(-ring * 3.5) * line(r - ring * 1.8, 0.008)));
    // Sparks over the bars on a snare.
    float s = hash(vec2(i, floor(time * 18.0) + floor(px.y / 2.0) * 3.7));
    if (bar_ && up > top + 2.0 && up < top + 16.0 && s > 1.0 - 0.22 * snare) c = brighter(c, lit(cap(), 0.8));
  } else if (up < -2.0) {
    float down = (-up - 3.0) / (dots.y - ground_), deep = down * 0.55 * tall;
    float sway = floor(sin(px.y * 0.9 + time * 3.0) * (0.4 + 1.4 * kick) * down + 0.5);
    float j = floor((px.x + sway - lead) / slot), k = px.x + sway - lead - j * slot, u = (j + 0.5) / n;
    if (j >= 0.0 && j < n && k < wide && deep < pow(band(u), 1.15) * tall) c = lit(bar(deep / tall), 0.6 * (1.0 - down) * (1.0 - down) + 0.05);
  } else {
    float x = abs(K.x) / (dots.x / dots.y * 0.5);
    c = lit(mix(cap(), bar(0.3), x), (up == -1.0 ? 1.0 : 0.45) * (0.75 + 0.7 * kick) * (1.0 - 0.75 * x * x));
  }
  show(over(c, was(qt_TexCoord0, 0.06)));
}
