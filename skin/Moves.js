.pragma library
/* Moveset engine. Drawing methods (pixel buffer, dithered bands, lofted wave) adapted from
   Moveset UI, https://github.com/finktheartist/moveset-ui. All shapes, colours, timings and cues below are new.

   MIT License
   
   Copyright (c) 2026 Justin Finkelman
   
   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:
   
   The above copyright notice and this permission notice shall be included in all
   copies or substantial portions of the Software.
   
   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
   SOFTWARE.
*/
const EW=610,EH=381,FROW=26,LIST={x:95,y:91,w:502,h:226};

// Each move draws into a small pixel buffer (one cell is two art pixels) that
// MoveLayer shows over the player. A move never changes what the player does:
// the command has already been sent when it starts, and it takes no input.
var BAY = [0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5].map(v => (v + .5) / 16)
function by4(x, y) { return BAY[(y & 3) * 4 + (x & 3)] }
var PM = new Uint8Array(512)
;(function() {
  let s = 7
  const a = []
  for (let i = 0; i < 256; i++) a.push(i)
  for (let i = 255; i > 0; i--) {
    s = s * 16807 % 2147483647
    const j = s % (i + 1), k = a[i]
    a[i] = a[j]; a[j] = k
  }
  for (let i = 0; i < 512; i++) PM[i] = a[i & 255]
})()
function smo(t) { return t * t * (3 - 2 * t) }
function cl(v, a, b) { if (a === undefined) { a = 0; b = 1 } return v < a ? a : v > b ? b : v }
function eo(t) { return 1 - Math.pow(1 - cl(t), 3) }
var sd = 1
function rnd() { sd = sd * 48271 % 2147483647; return sd / 2147483647 }
function noise(x, y) {
  const X = Math.floor(x), Y = Math.floor(y), fx = x - X, fy = y - Y
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
  const a = PM[X & 255], b = PM[(X + 1) & 255], c = Y & 255, d = (Y + 1) & 255
  return ((PM[a + c] * (1 - u) + PM[b + c] * u) * (1 - v) + (PM[a + d] * (1 - u) + PM[b + d] * u) * v) / 255
}
function hx(h) { return (0xff000000 | parseInt(String(h).slice(1), 16)) >>> 0 }
function hxs(a) { return a.map(hx) }
var CSS = {}
function css(c) { return CSS[c] || (CSS[c] = "#" + (c & 0xffffff).toString(16).padStart(6, "0")) }
var ROSE = hxs(["#fff0f0", "#ffb3b8", "#f0606c", "#d8301f", "#8a1a1a"])
var HOT = hxs(["#fffef2", "#ffe9a8", "#f7b531", "#e07a28", "#c2351f", "#7a2413"])
var DUST = hxs(["#ffffff", "#e6dcc8", "#8a7a6a"])
var GOLD = hx("#f7b531"), PALEGOLD = hx("#ffe9a8")

function palette(p) {
  const o = {}
  for (const k in p) o[k] = Array.isArray(p[k]) ? hxs(p[k]) : hx(p[k])
  return o
}

function grid(rows, pal) {
  const h = rows.length, w = rows[0].length, d = new Uint32Array(w * h)
  for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) if (pal[rows[j][i]]) d[j * w + i] = hx(pal[rows[j][i]])
  return { w: w, h: h, d: d }
}
var HEART = grid(["..kkk.kkk..", ".krrrkrrrk.", "krwwrrrrrdk", "krwrrrrrrdk", "krrrrrrrddk", ".krrrrrddk.", "..krrrddk..", "...krddk...", "....kdk....", ".....k....."],
  { k: "#5a1010", r: "#e8404a", w: "#ffffff", d: "#b8202c" })
var HALF = [0, 1].map(s => ({ w: 11, h: 10, d: HEART.d.map((c, i) => {
  const x = i % 11, y = (i / 11) | 0
  return (s ? x > 5 + (y & 2 ? 1 : -1) : x <= 5 + (y & 2 ? 1 : -1)) ? c : 0 }) }))

class Layer {
  constructor(w, h) {
    this.w = w; this.h = h
    this.b = new Uint32Array(w * h)
    // The first and last cell touched in each row, so empty space costs nothing.
    this.lo = new Int32Array(h).fill(w); this.hi = new Int32Array(h).fill(-1)
    // Runs to paint: x, y, length, next run of the same color. All reused, so a
    // frame leaves no garbage for the thread the desktop shares.
    this.q = new Int32Array(w * h * 4 + 4); this.colors = new Uint32Array(256); this.heads = new Int32Array(256)
    this.count = 0; this.kinds = 0; this.at = 0
    this.now = false; this.c = null; this.fills = []
  }
  begin() {
    const lo = this.lo, hi = this.hi, w = this.w
    if (this.now) for (let y = 0; y < this.h; y++) if (hi[y] >= 0) { this.b.fill(0, y * w + lo[y], y * w + hi[y] + 1); lo[y] = w; hi[y] = -1 }
    this.now = false; this.count = 0; this.kinds = 0; this.at = 0
    this.fills = []
  }
  run(x, y, n, c) {
    const colors = this.colors
    let at = this.at
    if (!this.kinds || colors[at] !== c) {
      at = 0
      while (at < this.kinds && colors[at] !== c) at++
      if (at === this.kinds) { colors[at] = c; this.heads[at] = -1; this.kinds++ }
      this.at = at
    }
    const k = this.count * 4, q = this.q
    q[k] = x; q[k + 1] = y; q[k + 2] = n; q[k + 3] = this.heads[at]
    this.heads[at] = this.count++
  }
  // A plain strip that skips the pixel buffer. Strips lie under the pixels.
  strip(x0, x1, y, c) {
    x0 = Math.max(0, Math.round(x0)); x1 = Math.min(this.w, Math.round(x1))
    if (x1 > x0) { this.run(x0, y, x1 - x0, c); this.now = true }
  }
  clip(r) { this.c = r ? [r.x, r.y, r.x + r.w, r.y + r.h] : null }
  p(x, y, c) {
    x = Math.floor(x); y = Math.floor(y)
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return
    const k = this.c
    if (k && (x < k[0] || y < k[1] || x >= k[2] || y >= k[3])) return
    this.b[y * this.w + x] = c
    if (x < this.lo[y]) this.lo[y] = x
    if (x > this.hi[y]) this.hi[y] = x
    this.now = true
  }
  // Say that this area may have been written to directly.
  touch(x0, y0, x1, y1) {
    x0 = Math.max(0, x0); x1 = Math.min(this.w - 1, x1)
    for (let y = Math.max(0, y0); y <= y1 && y < this.h; y++) { this.lo[y] = Math.min(this.lo[y], x0); this.hi[y] = Math.max(this.hi[y], x1) }
    this.now = true
  }
  span(x0, x1, y, c) {
    x0 = Math.max(0, Math.round(x0)); x1 = Math.min(this.w, Math.round(x1)); y = Math.round(y)
    if (y < 0 || y >= this.h) return
    const k = this.c
    if (k) { if (y < k[1] || y >= k[3]) return; x0 = Math.max(x0, k[0]); x1 = Math.min(x1, k[2]) }
    if (x1 <= x0) return
    this.b.fill(c, y * this.w + x0, y * this.w + x1)
    if (x0 < this.lo[y]) this.lo[y] = x0
    if (x1 - 1 > this.hi[y]) this.hi[y] = x1 - 1
    this.now = true
  }
  sq(x, y, s, c) { x = Math.round(x - s / 2); y = Math.round(y - s / 2); for (let j = 0; j < s; j++) for (let i = 0; i < s; i++) this.p(x + i, y + j, c) }
  rect(x, y, w, h, c, th) {
    if (th === undefined) th = 1
    x = Math.round(x); y = Math.round(y); w = Math.round(w); h = Math.round(h)
    for (let i = 0; i < w; i++) { if (th >= 1 || by4(x + i, y) < th) this.p(x + i, y, c); if (th >= 1 || by4(x + i, y + h - 1) < th) this.p(x + i, y + h - 1, c) }
    for (let j = 1; j < h - 1; j++) { if (th >= 1 || by4(x, y + j) < th) this.p(x, y + j, c); if (th >= 1 || by4(x + w - 1, y + j) < th) this.p(x + w - 1, y + j, c) }
  }
  art(S, x, y, f) {
    x = Math.round(x); y = Math.round(y)
    for (let j = 0; j < S.h; j++) for (let i = 0; i < S.w; i++) { let c = S.d[j * S.w + i]; if (c && f) c = f(c, i, j, x + i, y + j); if (c) this.p(x + i, y + j, c) }
  }
  blit(S, x, y, sx, sy) {
    const w = Math.max(1, Math.round(S.w * sx)), h = Math.max(1, Math.round(S.h * sy)), X = Math.round(x - w / 2), Y = Math.round(y - h)
    for (let j = 0; j < h; j++) { const v = Math.min(S.h - 1, ((j + .5) * S.h / h) | 0); for (let i = 0; i < w; i++) { const c = S.d[v * S.w + Math.min(S.w - 1, ((i + .5) * S.w / w) | 0)]; if (c) this.p(X + i, Y + j, c) } }
  }
  arc(cx, cy, R, a, half, cs, soft, thin) {
    if (soft === undefined) soft = 1
    const ca = Math.cos(a), sa = Math.sin(a), n = Math.ceil(half * 3.2), pts = []
    for (let q = 0; q <= n; q++) { const u = q / n * 2 - 1, f = R - half * .42 * u * u, l = u * half; pts.push([cx + ca * f - sa * l, cy + sa * f + ca * l]) }
    if (thin) { for (const t of pts) { const X = Math.round(t[0]), Y = Math.round(t[1]); if (soft >= 1 || by4(X, Y) < soft) { this.p(X, Y, cs[1]); this.p(X + 1, Y, cs[0]) } } return }
    for (const r of [[4, cs[0]], [2, cs[1]], [1, cs[2]]]) for (const t of pts) {
      const e = r[0], X = Math.round(t[0] - e / 2), Y = Math.round(t[1] - e / 2)
      for (let v = 0; v < e; v++) for (let k = 0; k < e; k++) if (soft >= 1 || by4(X + k, Y + v) < soft) this.p(X + k, Y + v, r[1])
    }
  }
  // Paint this frame: one fillRect per run of equal pixels, grouped by color.
  paint(ctx) {
    ctx.clearRect(0, 0, this.w, this.h)
    for (const f of this.fills) { ctx.fillStyle = f.style; ctx.fillRect(f.x, f.y, f.w, f.h) }
    if (!this.now) return 0
    this.flush(ctx)
    const b = this.b
    for (let y = 0; y < this.h; y++) {
      const o = y * this.w, end = o + this.hi[y] + 1
      for (let i = o + this.lo[y]; i < end;) {
        const c = b[i]
        if (!c) { i++; continue }
        let e = i + 1
        while (e < end && b[e] === c) e++
        this.run(i - o, y, e - i, c)
        i = e
      }
    }
    return this.flush(ctx)
  }
  flush(ctx) {
    const q = this.q, n = this.count
    for (let k = 0; k < this.kinds; k++) {
      ctx.fillStyle = css(this.colors[k])
      for (let r = this.heads[k]; r >= 0; r = q[r * 4 + 3]) ctx.fillRect(q[r * 4], q[r * 4 + 1], q[r * 4 + 2], 1)
    }
    this.count = 0; this.kinds = 0; this.at = 0
    return n
  }
}

// The clock, the running moves and the loose pixels. `host` answers where
// things are: rect(name) in cells, list() for the song list, pal() for colors.
class Engine {
  constructor(host) { this.host = host; this.m = new Map(); this.bits = []; this.L = null }
  get busy() { return this.m.size > 0 || this.bits.length > 0 || !!(this.L && this.L.now) }
  size(w, h) { if (!this.L || this.L.w !== w || this.L.h !== h) this.L = new Layer(w, h) }
  on(k) { return this.m.has(k) }
  go(key, dur, f, end) { this.stop(key); this.m.set(key, { dur: dur, f: f, end: end, t: 0, seen: {} }) }
  stop(key) { const m = this.m.get(key); if (!m) return; this.m.delete(key); if (m.end) m.end(m) }
  clear() { for (const k of Array.from(this.m.keys())) this.stop(k); this.bits = []; if (this.L) { this.L.begin() } }
  add(o) { this.bits.push(Object.assign({ vx: 0, vy: 0, g: 0, drag: 0, s: 1, age: 0 }, o)) }
  step(dt) {
    const L = this.L, s = dt / 1000
    if (!L) return
    L.begin()
    for (const e of Array.from(this.m.entries())) {
      const k = e[0], m = e[1]
      if (this.m.get(k) !== m) continue
      m.t += dt
      m.f(m.t, s, L, m)
      L.clip(null)
      if (m.t >= m.dur && this.m.get(k) === m) this.stop(k)
    }
    const keep = []
    for (const o of this.bits) {
      o.age += s
      if (o.age >= o.l) continue
      o.vx *= 1 - Math.min(1, o.drag * s)
      o.vy = o.vy * (1 - Math.min(1, o.drag * s)) + o.g * s
      o.x += o.vx * s; o.y += o.vy * s
      const k = o.age / o.l
      if (o.clip) L.clip(this.host.list())
      if (o.draw) o.draw(L, o, k)
      else L.sq(o.x, o.y, k > .7 ? Math.max(1, o.s - 1) : o.s, o.c)
      L.clip(null)
      keep.push(o)
    }
    this.bits = keep
  }

  // PULSE: play sends three bars from the key to the playing row, pause draws them back.
  pulse(keyName, on) {
    const H = this.host
    this.go("pulse", 360, (t, s, L) => {
      const k = H.rect(keyName), T = H.pal(), V = H.list()
      if (!k) return
      const kx = k.x + k.w / 2, ky = k.y + k.h / 2, big = k.w > 13
      let r = H.rect("playing")
      if (r && V && (r.y + r.h < V.y + 4 || r.y > V.y + V.h - 4)) r = null
      const near = r && ky > r.y && ky < r.y + r.h, p = on ? t : 360 - t
      const e = cl((on ? t : t - 190) / 170)
      if (e > 0 && e < 1 && big) for (let i = 0; i < 2; i++) { const g = 1 + Math.round((on ? e : 1 - e) * 7) - i * 3; if (g > 0) L.rect(k.x - g, k.y - g, k.w + 2 * g, k.h + 2 * g, T.ring[i ? 0 : 1], i ? 1 : e > .6 ? .5 : 1) }
      if (r && !near) {
        const tx = cl(kx, r.x + 16, r.x + r.w - 16), ty = ky > r.y ? r.y + r.h : r.y, D = Math.hypot(tx - kx, ty - ky) - 2, A = Math.atan2(ty - ky, tx - kx), r0 = k.h / 2 + 5
        for (let i = 0; i < 3; i++) { const o = r0 + (p / 215) * D - i * 17; if (o < r0 || o > D) continue; L.arc(kx, ky, o, A, 6 + 20 * o / D, T.ring) }
      }
      if (r) {
        const h = cl(((near ? t : p) - (near ? 30 : 200)) / 150)
        if (h > 0 && h < 1) {
          L.clip({ x: V.x - 3, y: V.y, w: V.w + 5, h: V.h })
          const g = Math.round(h * 4)
          L.rect(r.x - g + 1, r.y - g, r.w + 2 * g - 2, r.h + 2 * g, T.ring[0], h > .55 ? .5 : 1)
          L.rect(r.x - g + 2, r.y - g + 1, r.w + 2 * g - 4, r.h + 2 * g - 2, T.ring[2], h > .55 ? .5 : 1)
          if (on) for (let i = 0; i < 7; i++) { const q = Math.round((2 + 6 * noise(i * 3.1, t * .02)) * Math.sin(h * 3.14)); for (let j = 0; j < q; j++) { L.p(r.x + r.w * .62 + i * 4, r.y + r.h / 2 + 4 - j, T.ink); L.p(r.x + r.w * .62 + i * 4 + 1, r.y + r.h / 2 + 4 - j, T.ink) } }
          L.clip(null)
        }
      }
    })
  }

  // CHARM: a heart hops from the button to the song and the row blushes. Unlike breaks it in two.
  charm(b, row, textWidth, on, inList) {
    const X0 = b.x + b.w / 2, Y0 = b.y + b.h / 2
    if (!on) {
      for (const i of [0, 1]) this.add({ x: X0, y: Y0, vx: i ? 26 : -26, vy: -46, g: 300, l: .36, draw(L, o, k) { L.art(HALF[i], o.x - 5, o.y - 5, (c, u, v, x, y) => k > .65 && by4(x, y) > (1 - k) * 2.8 ? 0 : c) } })
      return
    }
    if (!row) row = { x: b.x - 40, y: b.y - 6, w: 60, h: b.h }
    const tx = row.x + Math.max(6, Math.min(row.w - 90, textWidth)), ty = row.y + 8
    let burst = false
    this.go("charm", 410, (t, s, L) => {
      const k = cl(t / 230), z = 1 - Math.pow(1 - k, 1.6), x = X0 + (tx - X0) * z, y = Y0 + (ty - Y0) * z - Math.sin(z * Math.PI) * 15
      if (k < 1) { L.art(HEART, x - 5, y - 5); if (s) for (let i = 0; i < 3; i++) this.add({ x: x + 4 + i * 5 + rnd() * 5, y: y + (rnd() - .5) * 5, vy: 10, l: .12 + rnd() * .12, c: ROSE[1 + (rnd() * 3 | 0)], s: i ? 1 : 2 }) }
      if (t < 120) L.rect(X0 - 5 - t / 30, Y0 - 5 - t / 30, 11 + t / 15, 11 + t / 15, ROSE[2], t > 70 ? .5 : 1)
      if (k >= 1) {
        if (!burst) { burst = true; for (let i = 0; i < 9; i++) { const a = i / 9 * 6.28; this.add({ x: tx, y: ty, vx: Math.cos(a) * 48, vy: Math.sin(a) * 34, drag: 3, l: .2 + rnd() * .12, c: ROSE[i % 3 + 1], s: 2 }) } }
        if (!inList) return
        const h = cl((t - 230) / 180), V = this.host.list(), top = Math.max(V.y, row.y)
        L.clip({ x: row.x, y: top, w: row.w, h: Math.min(row.y + row.h, V.y + V.h) - top })
        for (let j = 0; j < row.h; j++) for (let i = -7; i < 8; i++) { const w = (1 - Math.abs(i) / 8) * .9; for (const q of [-1, 1]) { const X = Math.round(tx + q * h * row.w * .75 - j * .5 * q + i * q), Y = Math.floor(row.y) + j; if (w > by4(X, Y) + .12) L.p(X, Y, ROSE[Math.abs(i) < 2 ? 0 : 1]) } }
        L.rect(row.x, row.y, row.w, row.h, ROSE[2], h > .5 ? .5 : 1)
        L.clip(null)
      }
    })
  }

  // TIDE: the water in the volume bar stands up behind the thumb; let go and it breaks.
  // The wave follows the slider; it never holds the volume back.
  tide(from, mini) {
    const H = this.host, was = this.m.get("tide")
    if (was) { if (was.brk && was.brk.hit) was.brk = null; was.idle = 0; return }
    let pos = from, A = 0, sw = 0
    this.go("tide", 1e9, (t, s, L, m) => {
      const b = H.rect("volume"), v0 = H.volume(), T = H.pal(), before = pos, drag = v0 ? v0.dragging : false, EW = L.w
      if (!b || !v0) return this.stop("tide")
      const goal = v0.value
      if (s) { pos += (goal - pos) * (1 - Math.exp(-s * (drag ? 34 : 15))); if (Math.abs(goal - pos) < .002) pos = goal }
      const v = s ? (pos - before) / s : 0, push = cl(v), back = cl(-v / 1.3) * .3, want = m.brk ? 0 : Math.max(push, back)
      if (s) { A += (want - A) * (1 - Math.exp(-s * (want > A ? 11 : m.brk ? 0 : 1.3))); sw += (cl(Math.abs(v) * 1.2) - sw) * (1 - Math.exp(-s * 6)) }
      m.idle = want < .1 && Math.abs(goal - pos) < .01 ? (m.idle || 0) + s : 0
      const X0 = Math.round(b.x) + 2, X = Math.round(b.x + 3 + pos * (b.w - 6)), Y = Math.round(b.y) + 4
      if (!m.brk && A > .3 && m.idle > (drag ? .22 : .05)) m.brk = { t: 0, A: A }
      const tall = mini ? 18 + 24 * pos : 15 + 22 * pos
      let h = Math.min(tall * A, Math.max(0, X - X0) / .9), c = cl(A * 1.7 - .3), f = 0
      if (m.brk) {
        const B = m.brk
        B.t += s * 1000
        const e = B.t / 250
        f = smo(cl(e)); h = Math.min(tall * B.A * (1 - .1 * cl(e)), Math.max(0, X - X0) / .9); c = cl(B.A * 1.7 - .3)
        const rx = cl((EW - 6 - X) / Math.max(1, h), .25, 1)
        if (e >= 1 && !B.hit) {
          B.hit = 1
          for (let i = 0; i < 34 * B.A + 8; i++) { const a = -Math.PI * (.1 + rnd() * .72), q = (50 + rnd() * 95) * (.5 + B.A * .5); this.add({ x: X + h * rx * rnd(), y: Y - 1, vx: Math.cos(a) * q * (X > EW - 60 ? .55 : 1), vy: Math.sin(a) * q, g: 330, drag: .8, l: .34 + rnd() * .4, c: T.sea[rnd() * 4 | 0], s: 1 + (rnd() * 2.2 | 0) }) }
          sw = 1
        }
        if (e >= 1) { const d = cl((e - 1) / .8); h *= Math.pow(1 - d, 1.6); if (d >= 1) { m.brk = null; A = 0; h = 0 } }
      }
      const rx = cl((EW - 6 - X) / Math.max(1, h), .25, 1)
      if (pos > .02 && (h > 1 || sw > .06 || drag)) {
        const tip = wave(L, T, X0, X, Y, h, c, f, rx, t / 1000, .35 + sw)
        if (tip && h > 9 && !(m.brk && m.brk.hit) && rnd() < s * 40) this.add({ x: tip[0] - rnd() * 5, y: tip[1] - rnd() * 3, vx: 14 + rnd() * 36, vy: -18 - rnd() * 34, g: 230, l: .25 + rnd() * .3, c: T.sea[rnd() * 3 | 0], s: 1 + (rnd() * 1.7 | 0) })
      }
      if (!drag && !m.brk && m.idle > .12 && A < .31) this.stop("tide")
    })
  }

  // DECOY: a plush radio stands in while the list loads; the stitches round it are the progress.
  decoy(style) {
    const H = this.host, N = DOLL.seam.length, thr = hx("#d8301f"), thd = hx("#7a2413")
    this.go("decoy", 1300, (t, s, L, m) => {
      const V = H.list(), T = H.pal()
      if (!V || V.h < 40) return
      const CX = Math.round(V.x + V.w / 2), FY = Math.round(V.y + Math.min(V.h - 12, V.h / 2 + 50)), a0 = 300, a1 = 960
      const fade = t < 1040 ? cl(t / 130) : 1 - cl((t - 1040) / 200)
      if (fade > 0) L.fills.push({ x: V.x, y: V.y, w: V.w, h: V.h, style: style(fade) })
      const k = cl((t - a0) / (a1 - a0)), n = Math.floor(k * N)
      let y = FY, sx = 1, sy = 1
      if (t < 90) return
      if (t < 230) { const q = (t - 90) / 140; y = FY - 150 * (1 - q * q); sy = 1.12; sx = .92 }
      else if (t < a0) { const q = (t - 230) / 70; if (!m.seen.l) { m.seen.l = 1; this.puffs(CX, FY, 8, 34, 14) } sy = 1 - .24 * Math.cos(q * 1.57); sx = 1 + .16 * Math.cos(q * 1.57) }
      else if (t < a1) sy = 1 + .02 * Math.sin(t / 50)
      else if (t < 1040) { const q = (t - a1) / 80; sy = 1 - .3 * q; sx = 1 + .2 * q }
      else {
        if (!m.seen.p) {
          m.seen.p = 1
          this.puffs(CX, FY - 24, 22, 40, 70); this.puffs(CX, FY - 40, 10, 16, 50)
          const cs = hxs(["#f3deb0", "#e07f7c", "#a3d09c", "#f7b531"])
          for (let i = 0; i < 26; i++) { const a = rnd() * 6.28, v = 60 + rnd() * 120; this.add({ x: CX + (rnd() - .5) * 50, y: FY - 30 + (rnd() - .5) * 36, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 30, g: 190, drag: 1, l: .25 + rnd() * .3, c: cs[i & 3], s: 1 + (rnd() * 2 | 0) }) }
        }
        return
      }
      L.clip(V)
      L.blit(DOLL, CX, y, sx, sy)
      L.clip(null)
      if (t >= a0 && t < a1) {
        const X = CX - DOLL.w / 2, Y = Math.round(y - DOLL.h * sy), key = H.rect("refresh")
        DOLL.seam.forEach((q, i) => {
          const x = Math.round(X + q[0]), yy = Math.round(Y + q[1] * sy)
          if (i < n) for (let j = -2; j < 3; j++) { L.p(x + j, yy + j, thd); L.p(x + j, yy - j, thr) }
          else { L.p(x, yy, hx("#4a2b2f")); L.p(x + 1, yy, hx("#ffffff")); L.p(x, yy - 1, hx("#ffffff")); L.p(x + 1, yy + 1, hx("#e6dcc8")) }
        })
        if (key && n < N) {
          const kx = key.x + key.w / 2, ky = key.y + key.h / 2, tx = X + DOLL.seam[n][0], ty = Y + DOLL.seam[n][1] * sy, M = Math.ceil(Math.hypot(tx - kx, ty - ky)) + 20
          let lx, ly
          for (let i = 0; i <= M; i++) {
            const u = i / M, x = Math.round(kx + (tx - kx) * u), yy = Math.round(ky + 6 + (ty - ky - 6) * u + Math.sin(u * Math.PI) * 22)
            if (x === lx && yy === ly) continue
            lx = x; ly = yy
            if (yy > Y + 7 && yy < Y + 55 && x > X + 5 && x < X + 75 && Math.hypot(x - tx, yy - ty) > 9) continue
            L.p(x, yy + 1, thd); L.p(x, yy, thr)
          }
          for (let i = 0; i < 7; i++) { L.p(tx + i, ty - i, T.ink); L.p(tx + i + 1, ty - i, hx("#ffffff")) }
        }
      }
    })
  }
  puffs(x, y, n, wide, up) {
    for (let i = 0; i < n; i++) { const q = i & 1 ? 1 : -1, r = 3 + rnd() * 5; this.add({ x: x + q * wide * (.05 + rnd() * .95), y: y - rnd() * 4, vx: q * (20 + rnd() * 70), vy: -up * rnd(), drag: 4, l: .24 + rnd() * .26, draw(L, o, k) { puff(L, o.x, o.y, r, k, DUST) } }) }
  }

  // LIFT: the real rows, moved in whole pixels from where they were to where they belong.
  // rows: [{from, to, set(dx, dy, up), }]; row is the height of one row in cells.
  lift(rows, row) {
    const H = this.host, end = () => rows.forEach(r => r.set(0, 0, false))
    this.go("lift", 560 + Math.min(rows.length, 10) * 20 + 90, (t, s, L, m) => {
      const T = H.pal(), V = H.list(), ctl = H.rect("sort")
      rows.forEach((r, i) => {
        const up = eo((t - i * 12) / 130), mv = smo(cl((t - 170) / 380)), dr = cl((t - 560 - Math.min(i, 10) * 20) / 90), way = Math.sign(r.to - r.from)
        r.set(Math.round(way * Math.sin(mv * Math.PI) * 5), Math.round((r.from - r.to) * row * (1 - mv) - 3 * up * (1 - dr * dr)), up > 0 && dr < 1)
        if (dr >= 1 && !m.seen[i]) {
          m.seen[i] = 1
          const q = r.rect()
          if (q && q.y > V.y - 10 && q.y < V.y + V.h - 8) for (let j = 0; j < 9; j++) this.add({ clip: 1, x: q.x + rnd() * q.w, y: q.y + q.h, vx: (rnd() - .5) * 50, vy: -6 - rnd() * 22, drag: 3, l: .16 + rnd() * .2, c: T.ring[j % 3 ? 1 : 0], s: 1 + (rnd() * 2 | 0) })
        }
      })
      if (ctl && t < 560) {
        const kx = ctl.x + 6, ky = ctl.y + 6, A = Math.atan2(118, 210)
        for (let i = 0; i < 7; i++) { const o = 12 + t * .66 - i * 14; if (o < 12 || o > 300) continue; L.arc(kx, ky, o, A, 8 + o * .42, i & 1 ? [T.ring[1], T.ring[2]] : T.ring, t > 380 ? (560 - t) / 180 : o > 220 ? (300 - o) / 80 : 1, 1) }
      }
    }, end)
  }

  // BEAM: the row has already left the list; what gets hit is a copy standing in its old place.
  // copy: {x, y, w, h, set(dx, dy, flash)}; close(k) shuts the gap, 0 open to 1 closed.
  beam(hitX, copy, close, seed) {
    const H = this.host, W = Math.round(copy.w), RH = Math.round(copy.h), ox = hitX - copy.x, oy = Math.round(copy.y + 12)
    this.go("beam", 770, (t, s, L, m) => {
      const T = H.pal(), V = H.list()
      close(smo(cl((t - 640) / 120)))
      const fr = t >= 170 && t < 430, sh = fr ? [[1, 0], [-1, 1], [1, -1], [-1, 0]][Math.floor(t / 33) % 4] : [0, 0]
      copy.set(sh[0] * 2, sh[1], t < 170 ? 0 : fr && Math.floor((t - 170) / 65) % 2 === 1 ? 2 : 1)
      const f = cl((t - 350) / 280)
      L.clip(V)
      if (f > 0) this.eaten(L, copy.x, copy.y, W, RH, ox, f, seed, T.cover, s, T)
      L.clip({ x: V.x - 2, y: Math.max(V.y - 2, 0), w: V.w + 4, h: V.h + 4 })
      if (t < 130) {
        const k = t / 130
        if (s) for (let i = 0; i < 4; i++) { const a = rnd() * 6.28, d = 16 + rnd() * 16; this.add({ x: hitX + Math.cos(a) * d, y: oy + Math.sin(a) * d * .7, vx: -Math.cos(a) * d * 8, vy: -Math.sin(a) * d * 5.6, l: .11, c: HOT[1 + (i & 3)], s: 1 + (i & 1) }) }
        const r = 1 + k * 5
        for (let j = -7; j < 8; j++) for (let i = -7; i < 8; i++) { const q = Math.hypot(i, j) / r; if (q < 1) L.p(hitX + i, oy + j, q < .5 ? HOT[0] : q < .8 ? HOT[2] : HOT[4]) }
      }
      if (t >= 110 && t < 520) {
        const reach = cl((t - 110) / 60), amp = (1 - eo((t - 430) / 90)) * (1 + .08 * Math.sin(t * .4)), x1 = hitX, x0 = hitX - (hitX - V.x - 6) * reach
        for (let x = Math.floor(x0 - 8); x <= x1 + 4; x++) {
          const k = cl((x1 - x) / (x1 - V.x)), w = (3.5 + 4.5 * k) * amp * (x < x0 ? Math.sqrt(cl(1 - (x0 - x) / 8)) : x > x1 ? .6 : 1)
          if (w < .5) continue
          const M = Math.ceil(w * 1.7), u = x1 - x, n0 = (noise(u * .09 - t * .022, 3) - .5) * .5, n1 = (noise(u * .09 - t * .022, 90) - .5) * .5, q0 = (noise(u * .06 - t * .03, 50 - 3) - .5) * .35, q1 = (noise(u * .06 - t * .03, 50 + 3) - .5) * .35
          for (let j = -M; j <= M; j++) { const q = Math.abs(j) / w * (1 - (j > 0 ? n0 : n1)) - (j > 0 ? q1 : q0), c = q < .45 ? HOT[0] : q < .64 ? HOT[1] : q < .82 ? HOT[2] : q < 1 ? HOT[3] : q < 1.16 ? HOT[4] : q < 1.6 && (1.6 - q) * 1.4 > by4(x, oy + j) ? HOT[5] : 0; if (c) L.p(x, oy + j, c) }
        }
        if (s && reach >= 1) for (let i = 0; i < 3; i++) this.add({ x: x0 + 4, y: oy + (rnd() - .5) * 10, vx: 40 + rnd() * 110, vy: (rnd() - .5) * 150, g: 60, l: .14 + rnd() * .2, c: HOT[rnd() * 4 | 0], s: 1 + (rnd() * 2 | 0) })
      }
      L.clip(null)
    }, () => { close(1); copy.set(0, 0, -1) })
  }
  eaten(L, x0, y0, W, RH, ox, f, seed, cover, s, T) {
    for (let y = 0; y < RH; y++) {
      const n = (PM[((y >> 1) + seed) & 255] / 255 - .5) * 16 * Math.min(1, f * 6) * (1 - f * .2), l = Math.max(0, ox - f * (ox + 12) + n), r = Math.min(W, ox + f * (W - ox + 12) - n)
      if (r <= l) continue
      L.span(x0 - (l <= 0 ? 4 : 0) + l, x0 + r + (r >= W ? 4 : 0), y0 + y, cover)
      if (s && T) for (const e of [[l, -1], [r, 1]]) if (e[0] > 0 && e[0] < W && rnd() < .5) this.add({ x: x0 + e[0], y: y0 + y, vx: e[1] * (30 + rnd() * 120), vy: -50 + rnd() * 70, g: 200, l: .2 + rnd() * .34, c: rnd() < .5 ? HOT[1] : rnd() < .6 ? HOT[5] : T.ink, s: 1 + (rnd() * 2 | 0) })
    }
  }
  // UNDO: the row knits itself together where it was. rects() are the rows that came back.
  comeBack(rects, open) {
    const H = this.host
    this.go("back", 440, (t, s, L) => {
      const T = H.pal(), V = H.list(), f = 1 - eo((t - 90) / 330)
      open(smo(cl(t / 120)))
      if (f <= 0) return
      L.clip(V)
      rects().forEach((q, i) => {
        this.eaten(L, q.x, q.y, Math.round(q.w), Math.round(q.h), q.w * .89, f, i * 13 + 5, T.cover, 0, null)
        if (s && t < 330) for (let j = 0; j < 9; j++) { const e = j & 1 ? 1 : -1, x = q.w * .89 + e * f * q.w * (j & 1 ? .11 : .89); if (x > 0 && x < q.w) this.add({ clip: 1, x: q.x + x, y: q.y + rnd() * q.h, vx: -e * (36 + rnd() * 70), vy: (rnd() - .5) * 30, l: .1 + rnd() * .14, c: rnd() < .5 ? T.ring[1] : HOT[2], s: 1 + (rnd() * 2 | 0) }) }
        if (f < .35) L.rect(q.x, q.y, q.w, q.h, T.ring[1], f / .35)
      })
      L.clip(null)
    }, () => open(1))
  }

  // SNOOZE: one Z for a short timer, two for 30 minutes, three for longer, and a fog over the player.
  snooze(n) {
    const H = this.host
    if (!n) {
      const b = H.rect("sleep")
      this.stop("snooze")
      if (b) for (let i = 0; i < 12; i++) { const a = i / 12 * 6.28; this.add({ x: b.x + b.w / 2 + Math.cos(a) * 5, y: b.y + b.h / 2 + Math.sin(a) * 5, vx: Math.cos(a) * 50, vy: Math.sin(a) * 50, drag: 3, l: .26, c: i & 1 ? GOLD : PALEGOLD, s: 2 }) }
      return
    }
    this.go("snooze", 1200, (t, s, L) => {
      const T = H.pal(), b = H.rect("sleep"), P = H.rect("player")
      if (!b || !P) return
      const mx = Math.round(b.x + b.w / 2), my = Math.round(b.y + b.h / 2), env = cl(t / 260) * (1 - cl((t - 820) / 380))
      const px = Math.round(P.x) + 3, py = Math.round(P.y) + 3, pw = Math.round(P.w) - 6, ph = Math.round(P.h) - 6
      const thin = T.mist[0], thick = T.mist[1]
      L.touch(px, py, px + pw - 1, py + ph - 1)
      // The fog is sampled every eighth cell across and every second down, then dithered at full size.
      for (let y = 0; y < ph; y += 2) {
        const dep = Math.pow(y / ph, 1.5)
        let a = 0
        for (let x = 104; x < pw; x += 8) {
          const v = noise(x * .022 + t * .0016, y * .09 + 7) * .75 + noise(x * .06 + t * .003, y * .2 + 60) * .25
          const k = (v - .4) * 2.6 * env * (.25 + dep) * cl((x - 112) / 36)
          if (a > .03 || k > .03) for (let i = 0; i < 8 && x + i < pw; i++) {
            const g = a + (k - a) * i / 8, u = px + x + i
            if (g <= .03) continue
            for (let j = 0; j < 2 && y + j < ph; j++) {
              const th = BAY[((y + j) & 3) * 4 + ((x + i) & 3)], v2 = py + y + j
              if (g > th && u >= 0 && u < L.w && v2 >= 0 && v2 < L.h) L.b[v2 * L.w + u] = g > th + .3 ? thick : thin
            }
          }
          a = k
        }
      }
      const mk = eo(t / 260), mf = t > 900 ? 1 - cl((t - 900) / 280) : 0
      if (t < 1180) moon(L, mx, my - 20 * mk, T, t > 900 ? mf : 0)
      for (let i = 0; i < n; i++) { const q = cl((t - 110 - i * 190) / (1060 - i * 190)); if (q <= 0 || q >= 1) continue; const z = 9 + i * 3 + Math.round(q * 4), x = mx - 20 - q * (150 - i * 34) + Math.sin(q * 9 + i) * 3, y = my - 12 - q * (26 - i * 6) + Math.sin(q * 6 + i * 2) * 4; zed(L, x - z / 2, y - z / 2, z, T, q > .78 ? (1 - q) / .22 : 0) }
    })
  }

  // NIGHT SLASH and DAYBREAK. reveal(spans) opens holes in a picture of the old look;
  // spans[y] = [x0, x1, x0, x1...]. The new look is the live window underneath.
  slash(reveal, shake, done) {
    const lead = hx("#ffffff"), e1 = hx("#fff7de"), e2 = hx("#e8cb85"), e3 = hx("#4a3a1a")
    this.go("theme", 830, (t, s, L) => {
      const EW = L.w, EH = L.h, len = EH - 16, step = EW * .134, slope = .6 * Math.min(1, 381 / EH * 1.4), mid = EH / 2, open = cl((t - 400) / 420), gape = Math.pow(open, 3) * EW * 1.05, rows = []
      let hit = false
      for (let i = 0; i < 3; i++) { const p = (t - 60 - i * 80) / 110; if (p > .4 && p < 1.5) hit = true }
      for (let y = 0; y < EH; y++) {
        const iv = []
        for (let i = 0; i < 3; i++) {
          const p = cl((t - 60 - i * 80) / 110), k = (y - 8) / len
          let w = -1
          if (k >= 0 && k <= p) w = Math.pow(Math.sin(k * Math.PI), .55) * (6.5 + 5 * cl((t - 300) / 100))
          if (open) w = Math.max(0, w) + gape
          if (w < .6) continue
          const c = EW / 2 + (i - 1) * step + (mid - y) * slope
          const j = n => (PM[((y >> 1) + n * 61 + i * 17) & 255] / 255 - .5) * (.9 + 10 * cl(open * 2.5)) + (PM[((y >> 3) + n * 29 + i * 7) & 255] / 255 - .5) * 7 * cl(open * 2.5)
          iv.push([Math.round(c - w + j(1)), Math.round(c + w + j(2))])
        }
        iv.sort((a, b) => a[0] - b[0])
        const o = []
        for (const v of iv) { v[0] = Math.max(0, v[0]); v[1] = Math.min(EW, v[1]); if (v[1] <= v[0]) continue; const l = o[o.length - 1]; if (l && v[0] <= l[1]) l[1] = Math.max(l[1], v[1]); else o.push(v) }
        rows.push(o)
        for (const v of o) for (const e of [[v[0], 1], [v[1] - 1, -1]]) { const x = e[0], q = e[1]; if (x <= 0 || x >= EW - 1) continue; L.strip(x - q * 2, x - q * 2 + 1, y, e3); L.strip(x - q, x - q + 1, y, e1); L.strip(x, x + 1, y, e2); if (open) L.strip(x + q, x + q + 1, y, e3) }
      }
      for (let i = 0; i < 3; i++) {
        const p = (t - 60 - i * 80) / 110, X = Y => EW / 2 + (i - 1) * step + (mid - Y) * slope
        if (p > 0 && p < 1.25) {
          const y = 8 + len * Math.min(1, p)
          for (let j = 0; j < 44; j++) L.sq(X(y - j), y - j, Math.max(1, 6 - (j / 7 | 0)), j < 16 ? lead : e2)
          if (s && p < 1) for (let j = 0; j < 4; j++) this.add({ x: X(y), y: y, vx: (rnd() - .5) * 220, vy: (rnd() - .6) * 180, g: 260, l: .2 + rnd() * .35, c: [e1, e2, lead][rnd() * 3 | 0], s: 1 + (rnd() * 2 | 0) })
        }
      }
      reveal(rows)
      shake(hit ? (Math.floor(t / 33) % 2 ? 1 : -1) : 0)
    }, done)
  }
  daybreak(ox, reveal, done) {
    const col = hxs(["#fffbe0", "#ffe066", "#f7b531", "#e07a28", "#c2351f"]), IN = [22, 15, 10, 5, 2, 0], RAY = 26, STEPS = 8
    // The rim is a star with 26 rays; R is how far the rim reaches past the circle.
    const R = []
    for (let i = 0; i < STEPS; i++) { const q = Math.abs(i / STEPS - .5) * 2; R.push(q * q - .4) }
    this.go("theme", 860, (t, s, L) => {
      const EW = L.w, EH = L.h, px = cl(ox, 40, EW - 40), py = -6, far = Math.hypot(Math.max(px, EW - px), EH) + 40
      const k = cl(t / 850), r = (k * k * .7 + k * .3) * far, amp = Math.min(46, r * .45), rings = []
      for (const d of IN) {
        const cross = []
        for (let y = 0; y < EH; y++) cross.push([])
        const pt = i => { const a = i / (RAY * STEPS) * 2 * Math.PI, q = Math.max(0, r + R[i % STEPS] * amp - d); return [px + Math.cos(a) * q, py + Math.sin(a) * q] }
        let p = pt(0)
        for (let i = 1; i <= RAY * STEPS; i++) {
          const n = pt(i), a = p[1] < n[1] ? p : n, b = p[1] < n[1] ? n : p
          for (let y = Math.max(0, Math.ceil(a[1] - .5)); y < EH && y + .5 < b[1]; y++) cross[y].push(a[0] + (b[0] - a[0]) * (y + .5 - a[1]) / (b[1] - a[1]))
          p = n
        }
        for (const c of cross) c.sort((m, n) => m - n)
        rings.push(cross)
      }
      const rows = []
      for (let y = 0; y < EH; y++) {
        // Each color shows only where the next ring in does not cover it.
        for (let n = IN.length - 1; n > 0; n--) {
          const c = rings[n][y], b = rings[n - 1][y]
          let j = 0
          for (let i = 0; i + 1 < c.length; i += 2) {
            let x = c[i]
            while (j + 1 < b.length && b[j] < c[i + 1]) {
              if (b[j + 1] > x) { if (b[j] > x) L.strip(x, b[j], y, col[n - 1]); x = b[j + 1] }
              j += 2
            }
            if (x < c[i + 1]) L.strip(x, c[i + 1], y, col[n - 1])
          }
        }
        const w = rings[5][y], o = []
        for (let i = 0; i + 1 < w.length; i += 2) o.push([Math.max(0, Math.round(w[i])), Math.min(EW, Math.round(w[i + 1]))])
        rows.push(o)
      }
      reveal(rows)
      if (s && k < .7) for (let i = 0; i < 3; i++) { const a = .15 + rnd() * 2.85; this.add({ x: px + Math.cos(a) * r, y: py + Math.sin(a) * r, vx: Math.cos(a) * 150, vy: Math.sin(a) * 150, drag: 1, l: .18 + rnd() * .25, c: col[rnd() * 3 | 0], s: 2 }) }
    }, done)
  }
}
function create(host) { return new Engine(host) }

function CRV(P, s) {
  const n = P.length - 1, f = s * n, i = Math.min(n - 1, Math.floor(f)), u = f - i, a = P[Math.max(0, i - 1)], b = P[i], c = P[i + 1], d = P[Math.min(n, i + 2)]
  const g = k => .5 * (2 * b[k] + (c[k] - a[k]) * u + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * u * u + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * u * u * u)
  return [g(0), g(1)]
}
function MIX(A, B, k) { return A.map((p, i) => [p[0] + (B[i][0] - p[0]) * k, p[1] + (B[i][1] - p[1]) * k]) }
var WAVE={bh:l=>[[-l,0],[-.62*l-.1,.08],[-.86,.32],[-.62,.6],[-.44,.76],[-.32,.85],[-.22,.88],[-.15,.86]],bc:l=>[[-l,0],[-.62*l-.1,.12],[-.88,.44],[-.5,.84],[-.1,1],[.28,.94],[.54,.72],[.58,.5]],bf:l=>[[-l,0],[-.62*l-.1,.1],[-.82,.3],[-.36,.56],[.12,.66],[.58,.54],[.9,.26],[1,.02]],
 fh:[[.1,0],[.08,.1],[.03,.25],[-.02,.42],[-.06,.58],[-.09,.7],[-.12,.8],[-.15,.86]],fc:[[.1,0],[-.1,.04],[-.28,.18],[-.31,.42],[-.15,.63],[.12,.74],[.37,.69],[.58,.5]],ff:[[.1,0],[.03,.02],[-.05,.12],[.02,.26],[.24,.36],[.52,.34],[.8,.18],[1,.02]]};
var WT=new Uint32Array(0);
function wave(L,T_,X0,X,Y,H,c,f,rx,t,sw){const C=T_.sea,on=H>2.5,w=Math.ceil(X-X0+4+(on?H*(rx+.15)+12:2)),h=Math.ceil((on?H*1.2:0)+14),ox=X-X0+2,oy=h-2;
 if(WT.length<w*h)WT=new Uint32Array(w*h);else WT.fill(0,0,w*h);
 const put=(x,y,q)=>{x=Math.round(ox+x);y=Math.round(oy-y);if(x>=2&&y>=0&&x<w&&y<=oy)WT[y*w+x]=q},sea=(x,y)=>{const q=noise(x*.11-t*2,y*.4+40)*3-y*.1;return q<1.05?C[2]:q<2.1?C[3]:C[4]};
 const hs=x=>Math.max(0,((Math.sin(x*.3-t*9)*.7+Math.sin(x*.13-t*6)*.6+.8)*sw+1)*cl((x-X0)/6)*cl((X-x)/3+.4));
 let tip=null,B;
 if(on){const l=cl((X-X0)/H,.7,2.3);B=MIX(MIX(WAVE.bh(l),WAVE.bc(l),c),WAVE.bf(l),f);const F=MIX(MIX(WAVE.fh,WAVE.fc,c),WAVE.ff,f),N=Math.ceil(H*5)+40,SX=x=>x>0?x*rx:x;
  for(let i=0;i<=N;i++){const s=i/N,p=CRV(B,s),q=CRV(F,s),px=SX(p[0])*H,py=p[1]*H+hs(X+p[0]*H)*Math.max(0,1-s*2.6),qx=SX(q[0])*H,qy=q[1]*H,th=Math.hypot(px-qx,py-qy),M=Math.ceil(th*1.3)+1,fw=1+cl(s*2-.6)*2*noise(s*22-t*5,7);
   for(let j=0;j<=M;j++){const r=j/M,d=r*th,y=py+(qy-py)*r,x=px+(qx-px)*r;
    if(d<fw||(s>.76&&noise(s*36-t*6,r*6)>.44+(r>.5?.2:0))){put(x,y,C[0]);continue}
    if(d<Math.min(3+s*2,1.5+Math.max(0,y)*.2)){put(x,y,C[1]);continue}
    const X_=Math.round(x+X),Y_=Math.round(y),deep=(y-1)/(5+H*.14);if(deep<1&&deep<by4(X_,Y_)*.9+.1){put(x,y,sea(X_,Y_));continue}
    const g=(((r*(4+H*.06)+noise(s*9-t*3,r*5)*1.2)%1)+1)%1;put(x,y,g<.2?C[5]:g<.48?C[4]:g<.74?C[3]:g<.88?C[2]:C[r>.72?4:3])}}
  const a=CRV(B,1);tip=[X+SX(a[0])*H,Y-a[1]*H]}
 for(let x=X0-X;x<=0;x++){const rest=Math.round(hs(x+X)),up=[1,2,3,4,5].find(k=>oy-rest-k>=0&&WT[(oy-rest-k)*w+Math.round(ox+x)]),top=up?rest+up-1:rest;for(let y=0;y<=top;y++)put(x,y,up||y<top-1||!top?sea(x+X,y):C[top-y?1:0])}
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){const q=WT[y*w+x],PX_=X-ox+x,PY=Y-oy+y;if(q){L.p(PX_,PY,q);continue}if(y>=oy)continue;const lf=x&&WT[y*w+x-1],rt=x<w-1&&WT[y*w+x+1],dn=WT[(y+1)*w+x],up=y&&WT[(y-1)*w+x];if(lf&&rt&&up&&dn)L.p(PX_,PY,lf);else if(lf||rt||up||dn)L.p(PX_,PY,T_.seaInk)}
 return tip}
var DOLL=(()=>{const w=80,h=70,d=new Uint32Array(w*h),P=(x,y,c)=>{if(x>=0&&y>=0&&x<w&&y<h)d[y*w+x]=hx(c)},ink='#4a2b2f',CL=['#fff6dd','#f3deb0','#dfbd84','#bf8f58'];
 const seam=[];for(let i=0;i<9;i++)seam.push([14+i*6.5,16]);for(let i=0;i<4;i++)seam.push([70,22+i*7]);for(let i=8;i>=0;i--)seam.push([14+i*6.5,49]);for(let i=3;i>=0;i--)seam.push([10,22+i*7]);
 const body=(x,y)=>{const cx=Math.max(16-x,x-63,0),cy=Math.max(21-y,y-44,0);return Math.hypot(cx,cy)<=10.3},arm=(x,y)=>Math.hypot((x-5.5)/6,(y-37)/5)<=1||Math.hypot((x-74.5)/6,(y-31)/5)<=1,foot=(x,y)=>Math.hypot((x-26)/9,(y-59)/6.5)<=1||Math.hypot((x-54)/9,(y-59)/6.5)<=1,all=(x,y)=>body(x,y)||arm(x,y)||foot(x,y);
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){if(!all(x,y))continue;const e=!all(x-1,y)||!all(x+1,y)||!all(x,y-1)||!all(x,y+1)||(body(x,y)?false:body(x-1,y)||body(x+1,y)||body(x,y-1)||body(x,y+1));let s=cl(.5+(y/h-.4)*2+(x/w-.5)*.7+(noise(x*.14,y*.18)-.5)*.8,0,2.99);P(x,y,e?ink:CL[Math.min(3,Math.floor(s)+(s%1>by4(x,y)?1:0))])}
 for(let i=0;i<10;i++){P(58+(i>>1),11-i,ink);P(59+(i>>1),11-i,'#8f84a6')}for(let j=-2;j<3;j++)for(let i=-2;i<3;i++)if(Math.hypot(i,j)<2.6)P(63+i,2+j,Math.hypot(i,j)>1.8?ink:'#f7b531');
 for(let y=21;y<37;y++)for(let x=16;x<65;x++){const e=x===16||x===64||y===21||y===36;if((x===16||x===64)&&(y===21||y===36))continue;P(x,y,e?ink:((x>>2)+(y>>2))&1?'#f0b0ae':'#e07f7c')}
 for(const c of [28,52]){for(let j=-7;j<8;j++)for(let i=-7;i<8;i++){const q=Math.hypot(i,j);if(q>7.2)continue;P(c+i,28+j,q>6.2?ink:q>4.6?(i+j<0?'#d6f1ca':'#7fbf9a'):'#a3d09c')}for(const [i,j] of [[-2,-2],[1,-2],[-2,1],[1,1]]){P(c+i,28+j,ink);P(c+i+1,28+j,ink);P(c+i,28+j+1,ink);P(c+i+1,28+j+1,ink)}}
 for(let i=0;i<17;i++)P(32+i,42+(i<2||i>14?-1:0),ink);for(let i=0;i<4;i++)for(let j=-1;j<2;j++)P(34+i*4,42+j,ink);
 return {w,h,d,seam}})();
function puff(L,x,y,r,k,cs){const a=cs[0],b=cs[1],c=cs[2];const q=r*(k<.3?.5+k*1.7:1);for(let j=Math.floor(-q-1);j<=q+1;j++)for(let i=Math.floor(-q-1);i<=q+1;i++){const d=Math.hypot(i,j);if(d>q)continue;const X=Math.round(x+i),Y=Math.round(y+j);if(k>.5&&(k-.5)*2.2>by4(X,Y))continue;L.p(X,Y,d>q-1?c:j>q*.3?b:a)}}
function zed(L, x, y, s, T, f) {
  const pts = [], seen = (X, Y) => !f || by4(X, Y) < f
  for (let i = 0; i < s; i++) for (let k = 0; k < (s > 9 ? 3 : 2); k++) pts.push([i, k], [i, s - 1 - k], [s - 1 - i + (k ? k - 1 : 0), i])
  for (const p of pts) for (const o of [[-1, 0], [1, 0], [0, -1], [0, 1], [1, 1], [-1, -1], [1, -1], [-1, 1]]) { const X = Math.round(x + p[0] + o[0]), Y = Math.round(y + p[1] + o[1]); if (seen(X, Y)) L.p(X, Y, T.zo) }
  for (const p of pts) { const X = Math.round(x + p[0]), Y = Math.round(y + p[1]); if (seen(X, Y)) L.p(X, Y, T.z) }
}
function moon(L, x, y, T, f) {
  for (let j = -10; j < 11; j++) for (let i = -10; i < 11; i++) {
    const a = Math.hypot(i, j), b = Math.hypot(i - 4.5, j + 3), X = Math.round(x + i), Y = Math.round(y + j)
    if (a > 9.6 || b < 7 || (f && by4(X, Y) >= f)) continue
    L.p(X, Y, a > 8.4 || b < 8.1 ? T.ink : i + j < -7 ? PALEGOLD : GOLD)
  }
}
