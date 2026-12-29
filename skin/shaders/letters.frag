#version 440
// The screen itself: takes the dots of a picture and writes them as letters, blocks or braille on glass.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float kind, time, pitch, kick, dark;
  vec2 dots, size;
  vec4 ground;
};
layout(binding = 1) uniform sampler2D picture;
layout(binding = 2) uniform sampler2D letters;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec4 spot(vec2 d) { return texelFetch(picture, ivec2(clamp(d, vec2(0.0), dots - 1.0)), 0); }
float letter(int n, vec2 in_) { ivec2 c = ivec2(pitch * vec2(2.0, 4.0)); return texelFetch(letters, ivec2(n % 16, n / 16) * c + ivec2(in_), 0).a; }
vec3 hue(vec4 c) { return c.rgb / max(c.a, 0.001); }
void main() {
  vec2 px = floor(qt_TexCoord0 * size), dot_ = floor(px / pitch), cell = floor(dot_ / vec2(2.0, 4.0)), in_ = px - cell * pitch * vec2(2.0, 4.0), sub = px - dot_ * pitch;
  vec2 corner = cell * vec2(2.0, 4.0);
  // The light of the whole letter, and of the dot under this pixel.
  vec4 all = 0.5 * (texture(picture, (corner + vec2(1.0, 1.0)) / dots) + texture(picture, (corner + vec2(1.0, 3.0)) / dots)), one = spot(dot_);
  int k = int(kind + 0.5);
  float mask = 0.0; vec4 c = one;
  vec2 m = (sub + 0.5) / pitch - 0.5;
  float round_ = 1.0 - smoothstep(0.36, 0.36 + 1.1 / pitch, length(m));
  bool asLetters = k == 3 || k == 5 || k == 0 && all.a < 0.62 && one.a < 0.95;
  if (k == 5) {
    c = spot(corner);
    float swap = c.a > 1.05 ? 14.0 : 2.0 + 5.0 * step(0.86, hash(cell + 9.0));
    int n = 16 + int(hash(cell + floor(time * swap + hash(cell) * 40.0) * 1.7) * 79.99);
    mask = letter(n, in_) * (0.25 + 0.95 * c.a) + 0.10 * c.a;
  } else if (asLetters) {
    c = all;
    float L = clamp(all.a, 0.0, 1.0);
    int n = int(clamp(pow(L, 0.8) * 15.6, 0.0, 15.0));
    mask = letter(n, in_) * (0.45 + 0.8 * L) + (k == 3 ? 0.26 : 0.24) * L;
  } else if (k == 2) {
    // Solid blocks, a hair apart.
    float seam = sub.y >= pitch - 1.0 ? 0.62 : 1.0;
    mask = one.a * seam;
  } else mask = one.a * (round_ + 0.10);
  // Light spills over its neighbours.
  vec4 near = textureLod(picture, qt_TexCoord0, 2.0), wide = textureLod(picture, qt_TexCoord0, 4.0);
  float shine = 0.16 * clamp(near.a, 0.0, 1.0) + 0.24 * clamp(wide.a, 0.0, 1.0);
  vec3 spill = hue(near + wide), ink = hue(c);
  vec3 out_ = dark > 0.5 ? ground.rgb + spill * shine * (0.85 + 0.4 * kick) : mix(ground.rgb, spill, shine * 0.7);
  vec3 hot = dark > 0.5 ? vec3(1.0) : vec3(0.0);
  out_ = mix(out_, mix(ink, hot, clamp((c.a - 1.0) * 0.9, 0.0, 0.75)), clamp(mask, 0.0, 1.0));
  // The lines of the tube, and its darker corners.
  float row = sub.y < max(1.0, floor(pitch / 3.0)) ? 0.86 : 1.0;
  vec2 v = qt_TexCoord0 * 2.0 - 1.0; float edge = 1.0 - (dark > 0.5 ? 0.30 : 0.10) * pow(max(abs(v.x), abs(v.y)), 5.0);
  fragColor = vec4(out_ * mix(1.0, row, dark > 0.5 ? 1.0 : 0.5) * edge, 1.0) * qt_Opacity;
}
