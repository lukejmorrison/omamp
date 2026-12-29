#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// A valley of wire flown through for ever. Each row of it is what the bands were when it came up.
const float HOR = 0.02, CAM = 1.0, LENS = 0.52, DEEP = 0.62, WIDE = 0.8;
float cell(int row, int k) {
  k = 15 - abs(k % 30 - 15); row = (row + int(head)) % 20;
  if (row < 10) return at4(row < 5 ? (row < 2 ? (row < 1 ? h0 : h1) : row < 3 ? h2 : row < 4 ? h3 : h4) : (row < 7 ? (row < 6 ? h5 : h6) : row < 8 ? h7 : row < 9 ? h8 : h9), k);
  return at4(row < 15 ? (row < 12 ? (row < 11 ? h10 : h11) : row < 13 ? h12 : row < 14 ? h13 : h14) : (row < 17 ? (row < 16 ? h15 : h16) : row < 18 ? h17 : row < 19 ? h18 : h19), k);
}
float high(float X, int row) {
  float k = abs(X) / WIDE, f = fract(k); int i = int(k);
  float edge = smoothstep(0.6, 3.6, abs(X));
  return 2.5 * edge * mix(cell(row, i), cell(row, i + 1), f);
}
void main() {
  vec2 P = (qt_TexCoord0 - 0.5) * dots / dots.y;
  float dot1 = 1.0 / dots.y, low = 1e3; bool hidden = false;
  vec4 c = vec4(0.0);
  for (int i = 0; i < 19; i++) {
    float z0 = 0.62 + (float(i) - travel) * DEEP, z1 = z0 + DEEP;
    if (z1 < 0.25) continue;
    z0 = max(z0, 0.25);
    float X0 = P.x * z0 / LENS, X1 = P.x * z1 / LENS, a = high(X0, i), b = high(X1, i + 1);
    float Y0 = HOR + (CAM - a) * LENS / z0, Y1 = HOR + (CAM - b) * LENS / z1;
    float far = exp(-0.13 * z0), pass = exp(-pow((z0 - ring * 11.0) * 0.9, 2.0)) * exp(-ring * 1.5);
    if (P.y <= low + dot1) c = brighter(c, lit(bar(0.12 + 0.62 * a + 0.5 * pass), (0.35 + 0.85 * far + pass) * line(P.y - Y0, 0.9 * dot1)));
    low = min(low, Y0);
    if (P.y <= low && P.y >= Y1) {
      float t = clamp((Y0 - P.y) / max(Y0 - Y1, 1e-4), 0.0, 1.0), z = 1.0 / mix(1.0 / z0, 1.0 / z1, t), X = P.x * z / LENS, h = mix(a, b, t);
      float g = (fract(X / WIDE + 0.5) - 0.5) * WIDE * LENS / z;
      c = brighter(c, lit(bar(0.12 + 0.62 * h + 0.5 * pass), (0.3 + 0.8 * far + pass) * line(g, 0.8 * dot1)));
      c = brighter(c, lit(bar(0.1 + 0.6 * h), 0.035 + 0.13 * h * far + 0.16 * pass));
    }
    low = min(low, Y1);
    if (P.y > low) { hidden = true; break; }
  }
  if (!hidden) {
    vec2 S = P - vec2(0.0, HOR - 0.13); float r = length(S), R = 0.245 + 0.035 * kick + 0.02 * bass;
    if (r < R) {
      float up = (S.y + R) / (2.0 * R), gap = 0.0;
      if (up > 0.42) { float s = fract((up - 0.42) * 9.0 - time * 0.25); gap = step(s, 0.16 + 0.6 * (up - 0.42)); }
      c = brighter(c, lit(bar(1.0 - 0.85 * up), (1.0 - gap) * (0.92 + 0.35 * kick) * smoothstep(R, R - 2.0 * dot1, r)));
    } else {
      c = brighter(c, lit(bar(0.8), 0.95 * exp(-ring * 2.2) * line(r - R - ring * 0.75, 1.1 * dot1)));
      c = brighter(c, lit(bar(0.6), 0.8 * exp(-ring2 * 2.2) * line(r - R - ring2 * 0.75, 1.0 * dot1)));
      c = brighter(c, lit(bar(0.75), 0.42 * exp(-(r - R) * 9.0) * (0.7 + 0.8 * kick)));
      // Two depths of stars.
      for (int i = 0; i < 2; i++) {
        vec2 q = floor(qt_TexCoord0 * dots / vec2(2.0, 4.0)) + vec2(floor(time * (i == 0 ? 1.2 : 3.0)), 0.0); float s = hash(q + float(i) * 57.0);
        vec2 in_ = mod(floor(qt_TexCoord0 * dots), vec2(2.0, 4.0)), one = floor(vec2(fract(s * 713.0), fract(s * 331.0)) * vec2(2.0, 3.99));
        bool big = fract(s * 177.0) > 0.86;
        if (s > (i == 0 ? 0.94 : 0.975) && (in_ == one || big && abs(in_.y - one.y) <= 1.0)) c = brighter(c, lit(beam(fract(s * 91.0)), (i == 0 ? 0.55 : 0.95) * (0.65 + 0.35 * sin(time * 3.0 + s * 900.0)) + 0.55 * snare * fract(s * 531.0)));
      }
    }
  }
  show(over(c, was(qt_TexCoord0, 0.045)));
}
