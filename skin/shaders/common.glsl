// Shared by the six pictures. Each is drawn small, one texel to a dot of the screen (2 x 4 dots to a
// letter), over what was there a frame ago. Out goes premultiplied color with the light in alpha;
// over 1 is overdriven. Letters.frag turns the dots into letters.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float time, dt, kick, snare, energy, bass, mid, treble;
  float ring, ring2;       // seconds since the last two kicks
  float spin, travel, head;
  vec2 dots;
  mat4 b0, b1, p0, p1, w0, w1, w2, f0, f1;
  mat4 c0, c1, c2, c3, c4, c5;
  mat4 h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, h15, h16, h17, h18, h19;
};
layout(binding = 1) uniform sampler2D prev;

float at4(mat4 m, int i) { return m[i & 3][i >> 2]; }
float at32(mat4 a, mat4 b, int i) { i = clamp(i, 0, 31); return i < 16 ? at4(a, i) : at4(b, i - 16); }
float soft32(mat4 a, mat4 b, float t) {
  float x = clamp(t, 0.0, 1.0) * 31.0, f = fract(x); int i = int(x);
  return mix(at32(a, b, i), at32(a, b, i + 1), f * f * (3.0 - 2.0 * f));
}
float band(float t) { return soft32(b0, b1, t); }
float peak(float t) { return soft32(p0, p1, t); }
float fall(float t) { float x = clamp(t, 0.0, 1.0) * 31.0; int i = int(x); return mix(at32(f0, f1, i), at32(f0, f1, i + 1), fract(x)); }
float point(int i) { i = clamp(i, 0, 47); return i < 16 ? at4(w0, i) : i < 32 ? at4(w1, i - 16) : at4(w2, i - 32); }
// The wave as one smooth line.
float wave(float t) {
  float x = clamp(t, 0.0, 1.0) * 47.0, f = fract(x); int i = int(x);
  float a = point(i - 1), b = point(i), c = point(i + 1), d = point(i + 2);
  return b + 0.5 * f * (c - a + f * (2.0 * a - 5.0 * b + 4.0 * c - d + f * (3.0 * (b - c) + d - a)));
}
vec3 stop16(int i) { i = clamp(i, 0, 15); return i < 4 ? c0[i].rgb : i < 8 ? c1[i - 4].rgb : i < 12 ? c2[i - 8].rgb : c3[i - 12].rgb; }
vec3 bar(float t) { float x = clamp(t, 0.0, 1.0) * 15.0; int i = int(x); return mix(stop16(i), stop16(i + 1), fract(x)); }
vec3 beam(float t) { float x = clamp(t, 0.0, 1.0) * 4.0; int i = int(x), j = min(4, i + 1); return mix(i < 4 ? c4[i].rgb : c5[0].rgb, j < 4 ? c4[j].rgb : c5[0].rgb, fract(x)); }
vec3 cap() { return c5[1].rgb; }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
mat2 rot(float a) { float s = sin(a), c = cos(a); return mat2(c, -s, s, c); }
vec4 lit(vec3 color, float light) { light = max(light, 0.0); return vec4(color * light, light); }
vec4 over(vec4 a, vec4 b) { return a + b * (1.0 - clamp(a.a, 0.0, 1.0)); }
vec4 brighter(vec4 a, vec4 b) { return a.a > b.a ? a : b; }
vec4 was(vec2 uv, float seconds) { vec4 old = texture(prev, uv) * exp(-dt / seconds); return max(old - 0.09 * dt * vec4(old.rgb / max(old.a, 0.001), 1.0), 0.0); }
float line(float d, float w) { return 1.0 - smoothstep(w * 0.5, w * 1.5, abs(d)); }
void show(vec4 c) { float over_ = max(1.0, c.a / 1.7); fragColor = c / over_; }
