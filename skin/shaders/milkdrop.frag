#version 440
#extension GL_GOOGLE_include_directive : require
#include "common.glsl"
// What was drawn flies out of the middle, turning; a ring of the 32 bands and the wave keep feeding it.
void main() {
  vec2 P = (qt_TexCoord0 - 0.5) * dots / dots.y;
  float r = length(P), a = atan(P.y, P.x), dot1 = 1.0 / dots.y;
  float zoom = exp(-dt * (0.42 + 0.35 * bass + 2.1 * kick)), turn = dt * (0.55 * sin(time * 0.21) + 0.5 * sin(r * 5.0 - time * 0.6) + 0.9 * kick * sign(sin(time * 0.37)));
  vec2 q = rot(turn) * P * zoom + dt * 0.05 * vec2(sin(P.y * 9.0 + time * 1.1), cos(P.x * 8.0 - time * 0.9));
  vec4 old = was(q * dots.y / dots + 0.5, 0.45);
  // The middle clears itself, so what is fed in there stays drawn lines and not a pool of light.
  old *= mix(exp(-dt * 7.0), 1.0, smoothstep(0.04, 0.24, r));
  vec4 c = vec4(0.0);
  float slow = time * 0.05;
  // The ring, the same on both sides, pushed out by the bands.
  float half_ = abs(atan(sin(a + spin * 0.4), cos(a + spin * 0.4))) / 3.14159, push = band(half_);
  float R = 0.115 + 0.05 * bass + 0.08 * kick + 0.15 * push + 0.014 * sin(a * 5.0 + time);
  // It sheds ripples that fly outward and wind up into arms. Worked out, not smeared, so they stay sharp to the edge.
  float out_ = log(max(r, 0.001) / R), u = out_ * 2.1 - spin * 0.85, wind = a + 0.9 * sin(time * 0.17) * out_ + spin * 0.22;
  if (out_ > 0.0) {
    float ripple = pow(0.5 + 0.5 * cos(6.28318 * u), 2.2), arms = 0.5 + 0.5 * sin(6.0 * wind + 3.0 * sin(u * 1.3 + time * 0.4));
    float L = ripple * (0.30 + 0.70 * arms) + 0.30 * pow(arms, 4.0);
    L *= (0.62 + 0.35 * energy + 0.55 * kick) * mix(1.0, 0.42, smoothstep(0.25, 1.05, r)) * smoothstep(0.0, 0.12, out_);
    c = lit(bar(0.5 + 0.5 * sin(1.9 * floor(u + 0.5) + slow * 6.283 + 1.2 * arms)), L);
  }
  c = brighter(c, lit(mix(cap(), bar(push), 0.35), (1.15 + 0.4 * kick) * line(r - R, 1.2 * dot1)));
  // The wave across, turning slowly.
  vec2 S = rot(spin * 0.25) * P; float reach = 0.62, x = S.x / reach * 0.5 + 0.5;
  float slope = (wave(x + 0.01) - wave(x - 0.01)) * 0.13 / (0.02 * 2.0 * reach);
  float w = (S.y - 0.13 * wave(x)) / sqrt(1.0 + slope * slope);
  if (abs(S.x) < reach) c = brighter(c, lit(mix(beam(abs(S.x) / reach), bar(0.5 + 0.5 * sin(slow * 5.0 + S.x * 5.0)), 0.6), 1.1 * line(w, 1.1 * dot1) * (1.0 - pow(abs(S.x) / reach, 4.0))));
  // A kick throws a ring; a snare throws sparks.
  c = brighter(c, lit(bar(0.95), 1.1 * exp(-ring * 5.0) * line(r - 0.12 - ring * 2.4, 1.6 * dot1)));
  vec2 g = floor(qt_TexCoord0 * dots);
  float spark = step(1.0 - 0.006 * snare, hash(g + floor(time * 24.0) * 7.31));
  c = brighter(c, lit(cap(), 1.7 * spark));
  // Two sparks that circle and leave tails.
  for (int i = 0; i < 3; i++) {
    float t = time * (0.9 + 0.23 * float(i)) + 2.1 * float(i);
    vec2 s = vec2(cos(t), sin(t * 1.31)) * vec2(0.55, 0.33) * (0.8 + 0.3 * energy);
    c = brighter(c, lit(bar(0.3 + 0.3 * float(i)), 1.3 * line(length(P - s), 2.4 * dot1)));
  }
  show(over(c, old * 0.8));
}
