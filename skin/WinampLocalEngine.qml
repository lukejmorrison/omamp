pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Plays files and YouTube songs through mpv, without a window (scripts/omamp-mpv.py). It starts with
// the first song and goes when nothing has been loaded for a while. The equalizer window turns the
// ten bands of it while it plays.
Item {
  id: root
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("../scripts/omamp-mpv.py")).replace(/^file:\/\//, ""))
  property int serial: 0
  // Asked for while the shell itself still loads and nothing can start.
  property var early: []
  property bool loaded: false
  property bool loading: false
  property bool playing: false
  property real position: 0
  property real duration: 0
  property int bitrate: 0
  property int samplerate: 0
  property int channels: 0
  property real volume: 0.8
  signal ended()
  signal failed(string text)

  function send(request) {
    if (!engine.running) return
    if (engine.processId === null) early.push(request)
    else engine.write(JSON.stringify(request) + "\n")
  }
  function wake() {
    if (engine.running) return
    engine.running = true
    send({ "do": "volume", to: volume * 100 })
    sendEq()
  }
  // A song will be asked for in a moment.
  function warm() { wake(); send({ "do": "warm" }); if (!loaded) rest.restart() }
  // Where the sound of a YouTube song is, when looking at its link already told. Good for a while.
  property var streams: ({})
  function seed(uri, stream, quality) {
    if (!stream || !stream.url) return
    var next = ({}), old = Object.keys(streams).filter(function(one) { return one !== uri }).slice(-39)
    old.forEach(function(one) { next[one] = root.streams[one] })
    next[uri] = { url: stream.url, agent: stream.agent, quality: quality, at: Date.now() }
    streams = next
  }
  function streamOf(uri) {
    var one = streams[uri], age = one ? (Date.now() - one.at) / 1000 : 0
    return one && one.quality === WinampLibrary.quality && age < 900 ? { url: one.url, agent: one.agent, age: age } : null
  }
  function load(uri, start, paused) {
    rest.stop()
    wake()
    serial++
    loaded = loading = true
    playing = paused !== true
    position = start || 0
    duration = 0
    bitrate = samplerate = channels = 0
    send({ "do": "load", id: serial, uri: uri, start: start || 0, paused: paused === true, quality: WinampLibrary.quality, stream: streamOf(uri) })
  }
  function prepare(uri) { if (engine.running && !streamOf(uri)) send({ "do": "prepare", uri: uri, quality: WinampLibrary.quality }) }
  function play() { if (loaded) { playing = true; rest.stop(); send({ "do": "play" }) } }
  function pause() { if (loaded) { playing = false; send({ "do": "pause" }) } }
  function stop() { var had = loaded; loaded = loading = playing = false; serial++; if (had) send({ "do": "stop" }); rest.restart() }
  function seek(seconds) {
    if (!loaded) return
    position = duration > 0 ? Math.min(duration, seconds) : seconds
    send({ "do": "seek", to: seconds })
  }
  function setVolume(value) { volume = Math.max(0, Math.min(1, value)); send({ "do": "volume", to: volume * 100 }) }

  // --- the equalizer ----------------------------------------------------------------
  readonly property var eq: [Skin.winampEqOn, Skin.winampEqPreamp, Skin.winampEqBands]
  onEqChanged: if (engine.running) eqLater.start()
  // A slider that is dragged says so on every step; one word in 30 ms is enough.
  Timer { id: eqLater; interval: 30; onTriggered: root.sendEq() }
  function sendEq() { send({ "do": "eq", on: Skin.winampEqOn, preamp: Skin.winampEqPreamp, bands: Skin.winampEqBands }) }

  function hear(line) {
    var said = null
    try { said = JSON.parse(line) } catch (error) { return }
    // News of a song that was left.
    if (!said || said.id !== serial || !loaded) return
    if (said.t === "state") {
      loading = said.loading
      playing = said.playing
      position = said.position
      if (said.duration > 0) duration = said.duration
      if (said.bitrate > 0) bitrate = said.bitrate
      samplerate = said.samplerate
      channels = said.channels
    } else if (said.t === "eof") {
      loaded = loading = playing = false
      ended()
    } else if (said.t === "error") {
      loaded = loading = playing = false
      failed(said.text)
    }
  }
  Process {
    id: engine
    stdinEnabled: true
    command: ["python3", "-I", root.script]
    stdout: SplitParser { onRead: function(line) { root.hear(line) } }
    onStarted: { var list = root.early; root.early = []; list.forEach(root.send) }
    onExited: if (root.loaded) { root.loaded = root.loading = root.playing = false; root.failed("The sound engine stopped") }
  }
  // Ten minutes after the last song it goes; a paused song keeps it.
  Timer { id: rest; interval: 600000; onTriggered: if (!root.loaded) engine.running = false }
}
