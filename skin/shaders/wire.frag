#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// A solid turning in the light, worked out for every dot, with its own hidden sides hidden.
const float TAU = 6.28318;
vec3 turned(vec3 p) { p.yz = rot(spin * 0.83) * p.yz; p.xz = rot(spin) * p.xz; return p; }
float solid(vec3 p) {
  float a = atan(p.z, p.x), m = smoothstep(-0.35, 0.35, sin(time * 0.19));
  // From a ring to a twisted, four-sided one and back.
  vec2 q = vec2(length(p.xz) - 1.0, p.y);
  float round_ = length(q) - 0.43;
  vec2 t = rot(a * 1.5 + time * 0.4) * q; t = abs(t) - 0.27;
  float square_ = length(max(t, 0.0)) + min(max(t.x, t.y), 0.0) - 0.09;
  float rough = 0.10 * mid * sin(a * 6.0 + time * 1.7) * sin(atan(q.y, q.x) * 3.0 - time) + 0.05 * treble * sin(a * 16.0 - time * 5.0);
  return (mix(round_, square_, m) - rough - 0.05 * kick) * 0.72;
}
void main() {
  vec2 P = (qt_TexCoord0 - 0.5) * dots / dots.y;
  float dot1 = 1.0 / dots.y;
  vec4 c = vec4(0.0);
  // Far behind it, a tunnel of rings that a kick sends out.
  float r = length(P), deep = 0.35 / max(r, 0.02), a = atan(P.y, P.x);
  float rings = abs(fract(deep * 1.6 + time * 0.35) - 0.5) * r * r / 0.35 / 1.6, rays = abs(fract(a / TAU * 24.0 + 0.03 * time) - 0.5) * TAU / 24.0 * r;
  float far = smoothstep(0.12, 0.7, r);
  c = lit(bar(0.15 + 0.3 * far), far * (0.11 + 0.3 * kick) * max(line(rings, 0.7 * dot1), 0.8 * line(rays, 0.6 * dot1)));
  c = brighter(c, lit(cap(), 0.36 * exp(-ring * 5.0) * line(r - 0.36 - ring * 2.2, 1.0 * dot1)));
  vec3 from = turned(vec3(0.0, 0.0, -4.0 + 0.7 * kick)), to = turned(normalize(vec3(P, 1.05))), sun = turned(normalize(vec3(-0.55, -0.75, -0.65)));
  float go = 1.9, d = 1.0; bool hit = false;
  float b = dot(from, to), miss = dot(from, from) - b * b;
  if (miss < 2.9) for (int i = 0; i < 56 && go < 6.2; i++) { d = solid(from + to * go); if (d < 0.006) { hit = true; break; } go += d; }
  if (hit) {
    vec3 p = from + to * go; vec2 e = vec2(0.012, 0.0);
    vec3 n = normalize(vec3(solid(p + e.xyy) - solid(p - e.xyy), solid(p + e.yxy) - solid(p - e.yxy), solid(p + e.yyx) - solid(p - e.yyx)));
    float light = max(dot(n, sun), 0.0), shine = pow(max(dot(reflect(to, n), sun), 0.0), 18.0), rim = pow(1.0 - abs(dot(n, to)), 3.0);
    float u = atan(p.z, p.x) / TAU, v = atan(p.y, length(p.xz) - 1.0) / TAU;
    float net = max(line(fract(u * 30.0 + 0.5) - 0.5, 0.075), line(fract(v * 12.0 + 0.5) - 0.5, 0.06));
    float L = 0.26 + 0.68 * light + 0.75 * shine + 0.25 * rim + net * (0.16 + 0.3 * light + 0.45 * snare) + 0.12 * kick;
    c = lit(mix(bar(0.05 + 0.95 * light), cap(), clamp(shine, 0.0, 0.8)), L);
    show(over(c, was(qt_TexCoord0, 0.05) * 0.4));
    return;
  }
  show(over(c, was((P * exp(-dt * 0.35)) * dots.y / dots + 0.5, 0.22)));
}
