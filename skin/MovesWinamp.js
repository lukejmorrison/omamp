.pragma library
.import "Moves.js" as M
// Moves for a skin with `moveset.profile: "winamp"`: a hi-fi front from the late
// nineties. Its keys only travel (`moveset.feel`, "mechanical"); what moves by itself
// is what such a front has: a spectrum on a small black screen, a lamp, a row of
// level lamps that holds its peak. Everything is made of square lamps, snaps up and
// falls at one speed. Every other moment is left out by the skin (`moveset.events`).

var seen = null, colors = null
function look(E) {
  var T = E.host.pal()
  if (T === seen) return colors
  var list = function(v, d) { return (Array.isArray(v) && v.length ? v : d).map(M.css) }
  seen = T
  colors = { cover: M.css(T.cover || 0xff000000), level: list(T.level, [0xff00d400, 0xffc8de00, 0xffee8400, 0xffdf2600]),
    gold: list(T.gold, [0xfffff6cf, 0xfff2b52a, 0xff6b4305]), edge: list(T.edge, [0xff10121e, 0xff75758c]), lamp: M.css(T.lamp || 0xff1be81b), peak: M.css(T.peak || 0xffc9cbd8) }
  return colors
}
function at(a, i) { return a[Math.min(i, a.length - 1)] }
function tint(c, a) { return "rgba(" + parseInt(c.slice(1, 3), 16) + "," + parseInt(c.slice(3, 5), 16) + "," + parseInt(c.slice(5, 7), 16) + "," + M.cl(a).toFixed(3) + ")" }
function dice(i, k) { return M.PM[(M.PM[(i * 31 + 7) & 255] + k * 57) & 255] / 255 }
function part(t, from, to) { return M.cl((t - from) / (to - from)) }
function run(E, key, dur, step, draw, end) {
  E.go(key, dur, function(t, s, L, m) {
    if (step) step(t, s, m, L)
    if (E.m.get(key) !== m) return
    if (!E.shapes) E.shapes = {}
    L.now = true
    E.shapes[key] = function(ctx) { draw(ctx, t, m) }
  }, function(m) { if (E.shapes) delete E.shapes[key]; if (end) end(m) })
}
function paint(ctx, E, cell, w, h) {
  ctx.setTransform(1, 0, 0, 1, 0, 0)
  ctx.clearRect(0, 0, w, h)
  if (!E.L) return
  E.L.fills.forEach(function(f) { ctx.fillStyle = f.style; ctx.fillRect(f.x * cell, f.y * cell, f.w * cell, f.h * cell) })
  var all = E.shapes || {}
  Object.keys(all).sort(function(a, b) { return (a === "theme") - (b === "theme") }).forEach(function(key) {
    ctx.save()
    ctx.scale(cell, cell)
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    all[key](ctx)
    ctx.restore()
  })
}
function box(ctx, x, y, w, h, c, a) { if (w > 0 && h > 0 && a > .01) { ctx.fillStyle = tint(c, a); ctx.fillRect(x, y, w, h) } }
// The color of lamp i of n, green at the foot and red at the top.
function lamp(T, i, n) { var k = n < 2 ? 0 : i / (n - 1); return at(T.level, k < .5 ? 0 : k < .7 ? 1 : k < .87 ? 2 : 3) }
// A small screen sunk in the metal: dark above and left, light below and right.
function screen(ctx, x, y, w, h, T, a) {
  box(ctx, x - .5, y - .5, w + 1, h + 1, at(T.edge, 1), a); box(ctx, x - .5, y - .5, w + .5, h + .5, at(T.edge, 0), a); box(ctx, x, y, w, h, T.cover, a)
}

// ---------------------------------------------------------------- SPECTRUM
// Play: a spectrum jumps up over the key, beats twice and falls, with a grey cap on
// every bar that comes down later. Pause: the bars only drop. On a wide key the
// spectrum runs along the key's own foot.
var BARS = 380, LOW = .75, STEP = 1
function pulse(E, name, on) {
  var H = E.host, dur = on ? BARS : 260
  run(E, "pulse", dur, null, function(ctx, t) {
    var k = H.rect(name), T = look(E), P = H.rect("player")
    if (!k) return
    var wide = k.w > 30, n = wide ? Math.floor((k.w - 4) / 2.5) : 25, w = n * 2.5 + .5, rows = wide ? 4 : 6, h = rows * STEP + .5
    var x = k.x + k.w / 2 - w / 2, y = wide ? k.y + k.h - h - 1 : k.y - h - 1.5
    // The strip above the key is short on a low window; never climb over the panel's own edge.
    if (!wide && P && !H.mini() && y < P.y - .5) y = P.y - .5
    var a = Math.min(1, t / 30) * (1 - part(t, dur - 70, dur))
    screen(ctx, x, y, w, h, T, a)
    for (var i = 0; i < n; i++) {
      var mid = 1 - Math.abs(i - (n - 1) / 2) / n, beat = on ? Math.abs(Math.sin(t / 380 * 6.2832 * (.75 + dice(i, 3) * .5) + dice(i, 1) * 2)) : 1
      var fall = on ? 1 - part(t, 230, 350) : 1 - part(t, dice(i, 5) * 60, 190), up = M.eo(part(t, 0, 50))
      var v = Math.round(rows * up * fall * (.35 + .65 * beat) * (.45 + .55 * dice(i, 2)) * (.6 + .6 * mid))
      var cap = Math.round(rows * (.45 + .55 * dice(i, 2)) * (.6 + .6 * mid) * (1 - part(t, on ? 260 : 90, dur - 20)))
      v = Math.min(rows, v); cap = Math.min(rows - 1, Math.max(v, cap))
      for (var j = 0; j < v; j++) box(ctx, x + .5 + i * 2.5, y + h - .25 - (j + 1) * STEP, 2, LOW, lamp(T, j, rows), a)
      if (cap > 0) box(ctx, x + .5 + i * 2.5, y + h - .25 - cap * STEP - .5, 2, .5, T.peak, a * .9)
    }
    // The key's own lamp blinks once, unless the key is a picture with nothing to add (`fx.bare`).
    if (!wide && !E.host.pal().bare) { var b = on ? 1 - part(t, 90, 260) : 0; box(ctx, k.x + 2, k.y + k.h - 3.5, k.w - 4, 1.5, T.lamp, b); }
  })
}

// ---------------------------------------------------------------- BOLT
// Like: the gold bolt strikes through the heart, takes one glint from top to foot and
// goes; a green lamp beside it blinks twice. Unlike: the lamp goes out.
var BOLT = [[5.2, -7], [-4.6, -1.2], [-.6, -.9], [-5.2, 7], [4.7, .7], [.7, .3]]
function bolt(ctx, x, y, k) {
  ctx.beginPath()
  BOLT.forEach(function(p, i) { ctx[i ? "lineTo" : "moveTo"](x + p[0] * k, y + p[1] * k) })
  ctx.closePath()
}
function charm(E, b, row, textWidth, on, inList) {
  var X = b.x + b.w / 2, Y = b.y + b.h / 2, H = E.host
  run(E, "charm", on ? 320 : 150, null, function(ctx, t) {
    var T = look(E), V = H.list(), lx = X - 8.25, ly = Y - 6.75
    if (inList && V && (Y < V.y || Y > V.y + V.h)) return
    if (inList && V) S.inside(ctx, V)
    var led = on ? (t < 90 || t > 150 && t < 250 ? 1 : .22) : t < 60 ? 1 : .22, gone = on ? 1 - part(t, 280, 320) : 1 - part(t, 110, 150)
    box(ctx, lx - .5, ly - .5, 4, 3, at(T.edge, 0), gone); box(ctx, lx, ly, 3, 2, T.lamp, led * gone); if (led > .5) box(ctx, lx, ly, 3, .5, "#d8ffd8", gone * .8)
    if (!on) return
    var fall = M.eo(part(t, 0, 60)), k = .98 + .5 * (1 - fall), y = Y - 9 * (1 - fall), a = Math.min(1, t / 20) * (1 - part(t, 250, 320))
    ctx.lineJoin = "miter"
    if (t > 50) S.glow(ctx, X, Y, 11, at(T.gold, 1), .55 * (1 - part(t, 60, 260)))
    bolt(ctx, X, y, k); ctx.lineWidth = 1.6; ctx.strokeStyle = tint(at(T.gold, 2), a); ctx.stroke()
    var g = ctx.createLinearGradient(X, y - 7 * k, X, y + 7 * k), s = M.cl(part(t, 80, 220))
    g.addColorStop(0, tint(at(T.gold, 1), a)); g.addColorStop(Math.max(.001, s * .84), tint(at(T.gold, 1), a)); g.addColorStop(.08 + s * .84, tint("#ffffff", a)); g.addColorStop(Math.min(.999, .16 + s * .84), tint(at(T.gold, s < 1 ? 0 : 1), a)); g.addColorStop(1, tint(at(T.gold, 1), a))
    ctx.fillStyle = g; ctx.fill()
    // Hard square sparks where it hits.
    var f = part(t, 55, 200)
    if (f > 0 && f < 1) for (var i = 0; i < 6; i++) {
      var q = i * 1.0472 + .4, d = 4 + 7 * M.eo(f), z = 1.1 * (1 - f)
      box(ctx, X + Math.cos(q) * d - z / 2, Y + Math.sin(q) * d * .8 - z / 2, z, z, at(T.gold, i & 1 ? 0 : 1), 1)
    }
  })
}

// ---------------------------------------------------------------- LEVEL
// Volume: a row of lamps lights over the groove up to the handle, green to red. The
// highest one reached stays lit alone for a moment and then steps down.
function tide(E, from, mini) {
  if (E.m.get("tide")) return
  var H = E.host, last = from, idle = 0, A = 0, now = null, peak = from, held = 0
  run(E, "tide", 1e9, function(t, s) {
    var b = H.rect("volume"), v = H.volume()
    now = null
    if (!b || !v) return E.stop("tide")
    if (v.dragging || Math.abs(v.value - last) > .001) idle = 0; else idle += s
    last = v.value
    if (v.value >= peak) { peak = v.value; held = 0 } else if (s) { held += s; if (held > .26) peak = Math.max(v.value, peak - s * 1.5) }
    if (s) A = idle < .3 ? Math.min(1, A + s * 20) : Math.max(0, A - s * 8)
    if (idle > .3 && A <= 0) return E.stop("tide")
    now = { x: b.x, w: b.w, y: b.y + b.h / 2, v: v.value }
  }, function(ctx, t) {
    if (!now || A <= .01) return
    var T = look(E), n = Math.max(6, Math.floor((now.w - .5) / 2)), w = n * 2 + .5, x = now.x + (now.w - w) / 2, y = now.y - (mini ? 7.75 : 8.25), h = 3
    var lit = now.v * n, top = Math.min(n - 1, Math.floor(peak * n - .001))
    screen(ctx, x, y, w, h, T, A)
    for (var i = 0; i < n; i++) {
      // The lamp at the handle flickers with the music it lets through.
      var on = i < Math.floor(lit) || i < lit && Math.floor(t / 45) % 2 === 0
      box(ctx, x + .5 + i * 2, y + .5, 1.5, h - 1, lamp(T, i, n), A * (on || i === top && peak > 0 ? 1 : .17))
      if (on) box(ctx, x + .5 + i * 2, y + .5, 1.5, .5, "#ffffff", A * .35)
    }
  })
}

var moves = { pulse: pulse, charm: charm, tide: tide }
