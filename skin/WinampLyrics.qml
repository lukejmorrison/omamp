import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "Lrc.js" as Lrc

// The words of the song playing, from the Omasing plugin's own helper, and which line is sung now.
Item {
  id: root
  property var service: null
  // On while a window shows lyrics; nothing is asked for otherwise.
  property bool active: false
  property bool playing: false
  // On while the line being sung is on show; without it the clock stands still.
  property bool following: true
  // What can be shown of this song: its words, and which line is being sung.
  readonly property bool sung: status === "synced"
  readonly property bool some: ["synced", "plain", "loading", "idle", "error", "missing"].indexOf(status) >= 0
  readonly property bool waiting: status === "loading" || status === "idle"
  readonly property string helper: Quickshell.env("HOME") + "/.config/omarchy/plugins/stappmus.lyrics/omasing-lyrics"
  readonly property var song: service ? service.currentLyricsSong : null
  readonly property string key: song ? [song.id, song.title, song.artist].join("|") : ""
  // "idle", "loading", "synced", "plain", "none", "instrumental", "missing" (no helper), "error"
  property string status: "idle"
  property var lines: []
  property var kept: ({})
  property var order: []
  property string asked: ""
  readonly property bool synced: status === "synced"
  readonly property string line: synced && current >= 0 && current < lines.length ? lines[current].text : ""
  property int current: -1

  // --- time. The player tells its place about once a second; the clock fills in between.
  readonly property real told: service ? service.positionSeconds : 0
  property real base: 0
  property double since: 0
  function now() { return base + (playing ? (Date.now() - since) / 1000 : 0) }
  function anchor(seconds) { base = seconds; since = Date.now(); find() }
  onToldChanged: anchor(told)
  onPlayingChanged: anchor(told)
  onFollowingChanged: if (following) find()
  function find() { current = synced ? Lrc.lineAt(lines, now() + 0.05) : -1 }
  Timer { interval: 100; repeat: true; running: root.active && root.following && root.synced && root.playing; onTriggered: root.find() }
  function seekTo(index) {
    var line = lines[index]
    if (!service || !line || line.time < 0 || !(service.lengthSeconds > 0)) return
    service.seekSeconds(line.time)
    anchor(line.time)
  }

  // --- the words -------------------------------------------------------------------
  function show(answer) {
    status = answer.status
    lines = answer.lines
    find()
  }
  function refresh() {
    if (!active) return
    if (key === "") { stop(); show({ status: "none", lines: [] }); return }
    if (kept[key]) { stop(); show(kept[key]); return }
    if (asked === key && fetch.running) return
    show({ status: "loading", lines: [] })
    asked = key
    // A song skipped past: its search is of no use any more.
    if (fetch.running) fetch.running = false
    else settle.restart()
  }
  function stop() { asked = ""; settle.stop(); fetch.running = false }
  function again() {
    var next = ({})
    for (var one in kept) if (one !== key) next[one] = kept[one]
    kept = next
    refresh()
  }
  function launch() {
    if (!active || asked === "" || asked !== key || fetch.running) return
    fetch.wanted = key
    fetch.command = ["sh", "-c", "[ -x \"$1\" ] || { echo '{\"state\":\"missing\"}'; exit 0; }; exec timeout 45 \"$1\" lyrics \"$2\"", "lyrics", helper, JSON.stringify(song)]
    fetch.running = true
  }
  function read(text) {
    var said = null
    try { said = JSON.parse(text) } catch (error) { }
    if (!said || typeof said !== "object") return { status: "error", lines: [] }
    if (said.state === "missing") return { status: "missing", lines: [] }
    if (said.state === "instrumental") return { status: "instrumental", lines: [] }
    if (said.state === "not-found") return { status: "none", lines: [] }
    if (said.state !== "ready") return { status: "error", lines: [] }
    var timed = Lrc.parse(said.syncedLyrics)
    if (timed.length) return { status: "synced", lines: timed }
    var words = Lrc.plain(said.plainLyrics || said.syncedLyrics)
    return { status: words.length ? "plain" : "none", lines: words }
  }
  function keep(name, answer) {
    if (answer.status === "error" || answer.status === "missing") return
    var next = ({}), names = order.filter(function(one) { return one !== name }).concat([name]).slice(-20)
    names.forEach(function(one) { next[one] = one === name ? answer : kept[one] })
    order = names
    kept = next
  }
  onKeyChanged: refresh()
  onActiveChanged: { if (active) { anchor(told); refresh() } else stop() }
  // Skipping through songs asks for the last one only.
  Timer { id: settle; interval: 250; onTriggered: root.launch() }
  Process {
    id: fetch
    property string wanted: ""
    stdout: StdioCollector { id: said }
    onExited: {
      if (wanted === root.asked && wanted === root.key) {
        var answer = root.read(said.text)
        root.asked = ""
        root.keep(wanted, answer)
        if (root.active) root.show(answer)
      } else if (root.asked !== "") settle.restart()
    }
  }
}
