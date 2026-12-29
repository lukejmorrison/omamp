pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// What the speakers play right now, for the spectrum and the visualizers. The listener runs only
// while something that shows it is on the screen and a song plays. Where nothing can be heard (a
// speaker elsewhere in the house, no sound server) `live` is false and the numbers are made up.
Item {
  id: root
  property bool live: false
  property var bands32: flat(32)
  property var bands19: flat(19)
  property var wave: flat(48)
  property real energy: 0
  property real bass: 0
  property real mid: 0
  property real treble: 0
  // A drum that has just been hit: up at once, gone in a fifth of a second. `kicks` and `snares` count them.
  property real kick: 0
  property real snare: 0
  property real flux: 0
  property int kicks: 0
  property int snares: 0
  // Goes up with each reading.
  property int frame: 0
  property var watchers: []
  property var needs: []
  readonly property bool wanted: watchers.length > 0
  // The most anyone who watches needs: "all" for a visualizer, "bars" for the spectrum of the main
  // window, "strip" for the few small ones it has when rolled up, which come ten times a second.
  readonly property string need: needs.indexOf("all") >= 0 ? "all" : needs.indexOf("bars") >= 0 ? "bars" : "strip"
  readonly property bool drums: wanted && need === "all"
  property bool listening: false
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("../scripts/winamp-fft.py")).replace(/^file:\/\//, ""))
  property int failures: 0
  property double heard: 0

  function flat(n) { var out = []; for (var i = 0; i < n; i++) out.push(0); return out }
  function watch(who, on, what) {
    var at = watchers.indexOf(who), next = needs.slice()
    if (on && at < 0) { needs = next.concat([what || "all"]); watchers = watchers.concat([who]) }
    else if (on && next[at] !== (what || "all")) { next[at] = what || "all"; needs = next }
    else if (!on && at >= 0) { next.splice(at, 1); needs = next; watchers = watchers.filter(function(one) { return one !== who }) }
  }
  function ask() { if (listener.running) listener.write(need + "\n") }
  onNeedChanged: if (wanted) ask()
  onDrumsChanged: if (!drums) { kick = 0; snare = 0; flux = 0 }
  function hit(low, high) {
    if (low > 0.05) { kick = Math.max(kick, low); kicks++ }
    if (high > 0.05) { snare = Math.max(snare, high); snares++ }
  }
  function fade(step) {
    var low = kick * Math.exp(-step / 0.12), high = snare * Math.exp(-step / 0.09)
    kick = low < 0.004 ? 0 : low
    snare = high < 0.004 ? 0 : high
  }
  // An animation that runs repaints the window all the time, so only where the drums are drawn.
  FrameAnimation { running: root.drums && (root.kick > 0 || root.snare > 0); onTriggered: root.fade(Math.min(0.1, frameTime)) }
  function number(value) { return typeof value === "number" && isFinite(value) ? Math.max(0, Math.min(1, value)) : 0 }
  function take(line) {
    var said = null
    try { said = JSON.parse(line) } catch (error) { return }
    if (!said || !Array.isArray(said.b) || said.b.length !== 32 || !Array.isArray(said.m) || said.m.length !== 19 || !Array.isArray(said.w) || said.w.length !== 48) return
    var now = Date.now()
    failures = 0
    if (said.e > 0.01) heard = now
    // A pause between two songs is still music; longer than that, it plays somewhere else.
    live = now - heard < 4000
    if (!live) return
    bands32 = said.b
    bands19 = said.m
    wave = said.w
    energy = said.e
    bass = number(said.bass)
    mid = number(said.mid)
    treble = number(said.treble)
    flux = number(said.flux)
    hit(number(said.kick), number(said.snare))
    frame++
  }

  onWantedChanged: {
    if (wanted) { failures = 0; again.stop(); listener.running = true }
    else { listener.running = false; again.stop(); live = false; heard = 0; kick = 0; snare = 0; flux = 0 }
  }
  Process {
    id: listener
    stdinEnabled: true
    onRunningChanged: { root.listening = running; if (running) root.ask() }
    command: ["python3", "-I", root.script]
    stdout: SplitParser { onRead: function(line) { root.take(line) } }
    onExited: {
      root.live = false
      if (root.wanted) { root.failures++; again.restart() }
    }
  }
  // The sound server can come back; ask less and less often.
  Timer { id: again; interval: Math.min(60000, 2000 * Math.pow(2, root.failures)); onTriggered: if (root.wanted) listener.running = true }

  property real beat: 0
  property int beats: 0
  Timer {
    interval: 40
    repeat: true
    // Bars alone make up their own.
    running: root.drums && !root.live
    onTriggered: {
      var t = root.beat += 0.04, thump = Math.pow(Math.max(0, Math.cos(t * 6.6)), 6), low = [], wave = []
      for (var i = 0; i < 32; i++) {
        var goal = 0.46 + 0.24 * Math.sin(t * 2.3 + i * 0.55) + 0.16 * Math.sin(t * 5.1 + i * 1.7) + thump * Math.max(0, 0.4 - i * 0.04) - i * 0.007
        low.push(root.bands32[i] + (Math.max(0.03, Math.min(1, goal)) - root.bands32[i]) * 0.4)
      }
      for (i = 0; i < 48; i++) wave.push((0.55 * Math.sin(i * 0.26 + t * 3) + 0.3 * Math.sin(i * 0.61 - t * 5)) * (0.6 + 0.4 * thump))
      root.bands32 = low
      root.wave = wave
      root.energy = 0.45 + 0.15 * Math.sin(t * 0.9)
      root.bass = 0.35 + 0.6 * thump
      root.mid = 0.45 + 0.2 * Math.sin(t * 1.7)
      root.treble = 0.35 + 0.2 * Math.sin(t * 2.9)
      // On every beat a kick, on every other one a snare too.
      var now = Math.floor(t * 6.6 / (2 * Math.PI) + 0.5)
      if (now !== root.beats) { root.beats = now; root.hit(0.85, now % 2 ? 0 : 0.8) }
      root.frame++
    }
  }
}
