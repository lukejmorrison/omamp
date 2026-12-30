pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../Api.js" as Api
import "Listen.js" as Listen

// What you listened to, kept on this computer (scripts/oma-history.py). The bar's own part of the
// player gives it the service, so it counts with every window shut. Looks once in two seconds
// while something plays and rests otherwise.
Item {
  id: root
  property var service: null
  property bool on: true
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("../scripts/oma-history.py")).replace(/^file:\/\//, ""))
  readonly property string trackId: service ? String(service.currentTrackId || "") : ""
  readonly property bool playing: !!service && service.playing === true && trackId !== ""

  // --- counting -------------------------------------------------------------------
  property var heard: Listen.fresh()
  // The service's own position stands still while no window is open.
  function place() { return placeOf(service) }
  function placeOf(s) {
    if (!s) return 0
    var at = s.useRemotePlayback ? Api.displayedRemotePosition(s.remotePlayback, s.pendingRemoteSeek, Date.now())
      : s.activePlayer ? s.activePlayer.positionSupported ? s.activePlayer.position : 0 : s.positionSeconds
    at = Math.max(0, Number(at) || 0)
    return s.lengthSeconds > 0 ? Math.min(s.lengthSeconds, at) : at
  }
  function seen() {
    var s = service
    if (!s || !trackId) return { id: "", playing: false }
    var from = s.useRemotePlayback && s.remotePlayback ? s.remotePlayback.contextUri : ""
    return { id: trackId, playing: playing, place: Math.round(place() * 1000), length: Math.round((Number(s.lengthSeconds) || 0) * 1000),
      song: { title: String(s.title || ""), artist: String(s.artist || ""), album: String(s.album || ""), context_uri: String(from || ""), device_name: String(s.playbackDeviceName || "") } }
  }
  function look() { if (on) add(Listen.move(heard, Date.now(), seen())) }
  onTrackIdChanged: look()
  onPlayingChanged: look()
  Timer { interval: 2000; repeat: true; running: root.on && root.playing; onTriggered: root.look() }
  // A song left behind is written down once it is sure it was left.
  Timer { id: left; interval: Listen.GRACE + 500; onTriggered: root.look() }

  // --- writing --------------------------------------------------------------------
  property var waiting: []
  property int failures: 0
  function add(events) {
    if (heard.parked) left.restart()
    if (!events.length) return
    waiting = waiting.concat(events.map(function(one) { return { args: ["record"], event: one } })).slice(-500)
    write()
  }
  function write() {
    if (hand.running || !waiting.length || later.running) return
    var first = waiting[0], many = 1
    if (first.event) while (many < waiting.length && many < 40 && waiting[many].event) many++
    hand.count = many
    hand.command = ["python3", "-I", script].concat(first.args, first.event ? ["--events", JSON.stringify(waiting.slice(0, many).map(function(one) { return one.event }))] : [])
    hand.running = true
  }
  Process {
    id: hand
    property int count: 0
    onExited: function(code) {
      if (code === 0 || root.failures >= 8) { root.waiting = root.waiting.slice(count); root.failures = 0 }
      else { root.failures++; later.restart(); return }
      root.revision++
      if (root.waiting.length) Qt.callLater(root.write)
      else root.refresh()
    }
  }
  Timer { id: later; interval: Math.min(60000, 1000 * Math.pow(2, root.failures)); onTriggered: root.write() }
  // The shell goes: hand over what is left without waiting for an answer.
  Component.onDestruction: {
    var rest = Listen.close(heard)
    waiting.forEach(function(one) { if (one.event) rest.push(one.event); else Quickshell.execDetached(["python3", "-I", script].concat(one.args)) })
    if (on && rest.length) Quickshell.execDetached(["python3", "-I", script, "record", "--events", JSON.stringify(rest)])
  }

  // --- reading --------------------------------------------------------------------
  // Read when the bar comes up and after every change, so a window that opens has it at once;
  // and again when one opens, for what omamp wrote. `watched`: such a window is open.
  property bool watched: false
  property int revision: 0
  property bool loaded: false
  readonly property bool loading: read.running && !loaded
  property var played: []
  property var recent: []
  property var rated: []
  property var songs: ({})
  onWatchedChanged: if (watched) refresh()
  onServiceChanged: if (service && !loaded) refresh()
  function refresh() { soon.restart() }
  Timer { id: soon; interval: 50; onTriggered: if (read.running) read.again = true; else read.running = true }
  Process {
    id: read
    property bool again: false
    command: ["python3", "-I", root.script, "shelf"]
    stdout: StdioCollector { id: said }
    onExited: function(code) {
      if (again) { again = false; root.refresh(); return }
      if (code !== 0) return
      var all = null
      try { all = JSON.parse(said.text) } catch (error) { return }
      root.played = all.top.map(root.item)
      root.recent = all.recent.map(root.item)
      root.rated = all.rated.map(root.item)
      root.songs = all.songs
      root.loaded = true
    }
  }
  // A song as the lists of the player know it.
  function item(row) {
    return { kind: "item", type: "track", id: row.track_id, uri: row.uri, name: row.title || "Untitled", subtitle: row.artist || "", album: row.album || "",
      artists: [], albumItem: null, parentContext: null, imageUrl: /^yt:/.test(row.uri) ? "https://i.ytimg.com/vi/" + row.uri.slice(3) + "/mqdefault.jpg" : "",
      durationMs: row.duration_ms || 0, externalUrl: /^yt:/.test(row.uri) ? "https://www.youtube.com/watch?v=" + row.uri.slice(3) : /^spotify:/.test(row.uri) ? "https://open.spotify.com/track/" + row.track_id : "" }
  }
  function idOf(song) { return song ? /^spotify:track:/.test(String(song.uri || "")) ? String(song.uri).slice(14) : song.type === "track" ? String(song.id || "") : "" : "" }
  function plays(id) { var one = songs[id]; return one ? one[0] : 0 }
  function stars(id) { var one = songs[id]; return one ? one[1] : 0 }
  function rate(song, count) {
    var id = idOf(song)
    if (!id || !(count >= 0 && count <= 5)) return
    var next = ({})
    for (var one in songs) next[one] = songs[one]
    next[id] = [plays(id), count]
    songs = next
    waiting = waiting.concat([{ args: ["rate", "--track-id=" + id, "--title=" + (song.name || ""), "--artist=" + (song.subtitle || ""), "--album=" + (song.album || ""),
      "--duration-ms=" + Math.round(song.durationMs || 0), "--rating=" + count] }])
    write()
  }
}
