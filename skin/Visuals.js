.pragma library

// What the shaders of WinampVisual.qml are told each frame: the skin's colors, and the sound as
// rows of numbers that move smoothly between two readings.

function part(color, at) { return parseInt(String(color).slice(-6).substr(at, 2), 16) / 255 }
function light(color) {
  function lin(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * lin(part(color, 0)) + 0.7152 * lin(part(color, 2)) + 0.0722 * lin(part(color, 4))
}
function contrast(a, b) { var x = light(a), y = light(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05) }
function hex(v) { var s = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16); return s.length < 2 ? "0" + s : s }
function mix(a, b, t) { return "#" + [0, 2, 4].map(function(at) { return hex(part(a, at) + (part(b, at) - part(a, at)) * t) }).join("") }
// Lifts a color off the ground until it can be seen, keeping its hue as far as that goes.
function seen(color, ground, least) {
  var to = light(ground) < 0.2 ? "#ffffff" : "#000000"
  for (var t = 0; t < 1; t += 0.1) { var c = mix(color, to, t); if (contrast(c, ground) >= least) return c }
  return to
}

// viscolor.txt as the program used it: 2 to 17 the analyzer from its top down, 18 to 22 the
// scope, 23 the peaks. A skin taken in before the player kept the list has four of them.
function palette(worn) {
  var fx = worn && worn.fx || {}, list = String(worn && worn.list || "#000000"), all = worn && worn.vis, four = fx.level || ["#29ce10", "#d6b521", "#d66600", "#ef3110"], bars = [], scope = []
  var whole = !!all && all.length >= 24
  for (var i = 0; i < 16; i++) {
    if (whole) bars.push(String(all[17 - i]))
    else { var at = i / 5, low = Math.min(2, Math.floor(at)); bars.push(mix(String(four[low]), String(four[low + 1]), at - low)) }
  }
  function middling(ground) { return bars.map(function(c) { return contrast(c, ground) }).sort(function(a, b) { return a - b })[5] }
  // The analyzer's own ground, unless its colors drown there.
  var ground = [whole ? String(all[0]) : list, list, "#000000"].sort(function(a, b) { return (middling(b) >= 2.5) - (middling(a) >= 2.5) })[0]
  bars = bars.map(function(c, i) { return seen(c, ground, 2.2 + i * 0.12) })
  var peak = seen(String(whole ? all[23] : fx.peak || "#bebebe"), ground, 3)
  for (i = 0; i < 5; i++) scope.push(whole ? String(all[18 + i]) : mix(peak, bars[4], i / 5))
  scope = scope.map(function(c) { return seen(c, ground, 3) })
  return { ground: ground, bars: bars, scope: scope, peak: peak }
}
function rgb(color) { return [part(color, 0), part(color, 2), part(color, 4)] }

// The letters the pictures are written in, 16 to a row: a ramp from nothing to full, then what rains.
var LETTERS = " .-:;=+*cox#%&8@" + "\uff71\uff72\uff73\uff74\uff75\uff76\uff77\uff78\uff79\uff7a\uff7b\uff7c\uff7d\uff7e\uff7f\uff80"
  + "\uff81\uff82\uff83\uff84\uff85\uff86\uff87\uff88\uff89\uff8a\uff8b\uff8c\uff8d\uff8e\uff8f\uff90" + "\uff91\uff92\uff93\uff94\uff95\uff96\uff97\uff98\uff99\uff9a\uff9b\uff9c\uff9d\uff66\uff70\uff65"
  + "0123456789ABCDEF" + "<>[]{}/\\|=+*:$#%"

// How many screen pixels one dot is wide; a letter is two of them wide and four high.
function pitch(mode, wide) {
  var dot = Math.max(wide < 420 ? 2 : 3, Math.round(Math.sqrt(wide) / 7.4))
  return mode === "rain" ? Math.max(3, Math.round(dot * 1.35)) : dot
}

var ROWS = 20
function fresh() {
  var state = { time: 0, spin: 0, travel: 0, head: 0, ring: 9, ring2: 9, hits: -1, bands: [], peaks: [], hang: [], fall: [], wave: [], rows: [], energy: 0, bass: 0, mid: 0, treble: 0, seed: 7 }, i
  for (i = 0; i < 32; i++) { state.bands.push(0); state.peaks.push(0); state.hang.push(0); state.fall.push(40 + i * 7 % 31) }
  for (i = 0; i < 48; i++) state.wave.push(0)
  // The valley is there from the start.
  state.bands = still().bands
  for (i = 0; i < ROWS; i++) state.rows.push(ridge(state))
  for (i = 0; i < 32; i++) state.bands[i] = 0
  return state
}
function chance(state) { state.seed = (state.seed * 16807) % 2147483647; return state.seed / 2147483647 }
function ridge(state) {
  var row = []
  for (var k = 0; k < 16; k++) { var v = Math.max(state.bands[k * 2], state.bands[k * 2 + 1]); row.push(0.05 + Math.pow(v, 1.5) * (0.35 + 0.85 * chance(state))) }
  return row
}
// Stands in for a song where nothing was heard yet: a picture that stands still needs a shape.
function still() {
  var bands = [], wave = []
  for (var i = 0; i < 32; i++) bands.push(Math.max(0.12, 0.62 + 0.22 * Math.sin(i * 0.7) + 0.12 * Math.sin(i * 1.9) - i * 0.011))
  for (i = 0; i < 48; i++) wave.push(0.6 * Math.sin(i * 0.27) + 0.3 * Math.sin(i * 0.71 + 1))
  return { bands: bands, wave: wave, energy: 0.5, bass: 0.6, mid: 0.5, treble: 0.4, kick: 0.15, snare: 0, kicks: 0 }
}
// One frame on. Gives the numbers of the rows of the valley that are new.
function move(state, step, sound) {
  var quick = 1 - Math.exp(-step * 38), slow = 1 - Math.exp(-step * 14), i, news = []
  state.time = (state.time + step) % 7200
  for (i = 0; i < 32; i++) {
    var v = state.bands[i] += (sound.bands[i] - state.bands[i]) * quick
    if (v >= state.peaks[i]) { state.peaks[i] = v; state.hang[i] = 0 }
    else { state.hang[i] += step; if (state.hang[i] > 0.35) state.peaks[i] = Math.max(v, state.peaks[i] - step * 2.4 * (state.hang[i] - 0.35)) }
    state.fall[i] = (state.fall[i] + step * (3 + 24 * v + 34 * sound.kick)) % 100000
  }
  for (i = 0; i < 48; i++) state.wave[i] += (sound.wave[i] - state.wave[i]) * quick
  ;["energy", "bass", "mid", "treble"].forEach(function(key) { state[key] += (sound[key] - state[key]) * slow })
  state.ring += step
  state.ring2 += step
  if (state.hits >= 0 && sound.kicks !== state.hits) { state.ring2 = state.ring; state.ring = 0 }
  state.hits = sound.kicks
  state.spin = (state.spin + step * (0.5 + 0.5 * state.energy + 2.2 * sound.kick)) % 12566.37
  state.travel += step * (1.5 + 1.6 * state.energy + 4.5 * sound.kick)
  while (state.travel >= 1) {
    state.travel -= 1
    state.head = (state.head + 1) % ROWS
    var last = (state.head + ROWS - 1) % ROWS
    state.rows[last] = ridge(state)
    if (news.indexOf(last) < 0) news.push(last)
  }
  return news
}
