#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// Two streams to a column, as fast and as bright as the band they fall in.
void main() {
  vec2 cells = floor(dots / vec2(2.0, 4.0) + 0.01), at = floor(qt_TexCoord0 * dots / vec2(2.0, 4.0));
  float t = at.x / max(cells.x - 1.0, 1.0), level = band(t), down = fall(t);
  vec4 c = vec4(0.0);
  for (int i = 0; i < 2; i++) {
    if (i == 1 && hash(vec2(at.x, 91.0)) < 0.6) continue;
    float a = hash(vec2(at.x, 3.1 + float(i) * 17.0)), b = hash(vec2(at.x, 8.7 + float(i) * 29.0)), tail = cells.y * (0.22 + 0.4 * b), whole = cells.y * 1.25 + tail + 4.0 + 14.0 * a;
    float p = down * (0.55 + 0.75 * a) + b * 400.0, turn = floor(p / whole), d = p - turn * whole - at.y;
    if (d < 0.0 || d > tail * 1.6) continue;
    float loud = (i == 0 ? 0.5 : 0.28) + 0.75 * level, L = loud * exp(-2.3 * d / tail);
    vec4 one = lit(bar(0.05 + (0.35 + 0.35 * level) * exp(-1.6 * d / tail)), L);
    if (d < 1.0) one = lit(cap(), 1.15 + 0.45 * level + 0.5 * snare);
    else if (d < 3.0) one = lit(mix(cap(), bar(0.45), 0.25 + 0.28 * d), max(L, 0.75) * (1.0 + 0.4 * snare));
    c = brighter(c, one);
  }
  // A snare lights letters all over; a kick is a wave falling through.
  float s = hash(at + floor(time * 15.0) * 3.3);
  if (s > 1.0 - 0.10 * snare) c = brighter(c, lit(cap(), 0.9));
  float front = at.y / cells.y - ring * 2.2;
  c.rgb *= 1.0 + 0.9 * exp(-front * front * 60.0) * exp(-ring); c.a *= 1.0 + 0.9 * exp(-front * front * 60.0) * exp(-ring);
  show(over(c, was(qt_TexCoord0, 0.10)));
}
