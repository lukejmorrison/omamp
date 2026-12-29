.pragma library

// Reads synced lyrics (LRC): "[01:02.50] words", several times on one line, an [offset:] in
// milliseconds, and word-by-word stamps, which are dropped. Lines come back in order of time
// as { time, text }; an empty line is a pause in the singing.
function parse(source) {
  var out = [], shift = 0
  String(source || "").slice(0, 262144).split(/\r\n|\r|\n/).forEach(function(line) {
    var rest = line.trim(), times = [], found
    var offset = /^\[offset:\s*([+-]?\d+)\s*\]$/i.exec(rest)
    if (offset) { shift = Number(offset[1]) / 1000; return }
    while ((found = /^\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]\s*/.exec(rest))) {
      times.push(Number(found[1]) * 60 + Number(found[2]) + (found[3] ? Number("0." + found[3]) : 0))
      rest = rest.slice(found[0].length)
    }
    if (!times.length) return
    var words = rest.replace(/<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>/g, "").replace(/\s+/g, " ").trim()
    times.forEach(function(time) { out.push({ time: time, text: words, at: out.length }) })
  })
  out.forEach(function(line) { line.time = Math.max(0, line.time - shift) })
  out.sort(function(a, b) { return a.time - b.time || a.at - b.at })
  return tidy(out)
}
// One pause between verses is enough, and none at the very end.
function tidy(lines) {
  var out = []
  lines.forEach(function(line) { if (line.text !== "" || out.length && out[out.length - 1].text !== "") out.push({ time: line.time, text: line.text }) })
  while (out.length && out[out.length - 1].text === "") out.pop()
  return out.slice(0, 800)
}
function plain(source) {
  var out = []
  String(source || "").slice(0, 262144).split(/\r\n|\r|\n/).forEach(function(line) {
    var words = line.trim()
    if (words !== "" || out.length && out[out.length - 1].text !== "") out.push({ time: -1, text: words })
  })
  while (out.length && out[out.length - 1].text === "") out.pop()
  return out.slice(0, 800)
}
// The line being sung at `seconds`; -1 before the first one.
function lineAt(lines, seconds) {
  var low = 0, high = lines.length - 1, at = -1
  while (low <= high) {
    var middle = (low + high) >> 1
    if (lines[middle].time <= seconds) { at = middle; low = middle + 1 } else high = middle - 1
  }
  return at
}

// How far line `at` has been sung at `now`, 0 to 1: from its own time to that of the next line. A
// line before a long pause is not drawn out over it, and the last one has a length made up from its words.
function sung(lines, at, now) {
  var line = lines[at], next = lines[at + 1]
  if (!line || line.time < 0) return 1
  var usual = 1.5 + 0.22 * line.text.length, long_ = next && next.time > line.time ? next.time - line.time : usual
  if (long_ > 6) long_ = Math.min(long_, Math.max(5, usual))
  // Sung to the end a moment before the next begins.
  return Math.max(0, Math.min(1, (now - line.time) / (long_ * 0.94)))
}
// The next line with words in it after `at`, or -1.
function after(lines, at) { for (var i = at + 1; i < lines.length; i++) if (lines[i].text !== "") return i; return -1 }
