import QtQuick
import Quickshell
import Quickshell.Io
import "plugin/skin" as SkinMod

ShellRoot {
  id: root

  readonly property string sockPath: Quickshell.env("TEAR_SOCK")
  readonly property bool plantBug: Quickshell.env("TEAR_PLANT_BUG") === "1"

  QtObject {
    id: fakeService
    property bool useRemotePlayback: false
    property bool hasLocalPlayer: true
    property bool accountConnected: true
    property bool playing: false
    property string currentTrackId: ""
    property string title: ""
    property real positionSeconds: 0
    property real lengthSeconds: 240
    property int playbackRefreshes: 0
    property int seekZeroCount: 0
    property var activePlayer: ({ loopSupported: false, shuffleSupported: false })
    property var remotePlayback: ({ repeatMode: "off", shuffle: false })
    property string repeatMode: "off"
    property bool shuffle: false
    property bool sonosControlAvailable: false
    property bool lyricsAvailable: true
    signal operationFailed(string reason)
    function loadPlaybackState() { playbackRefreshes++ }
    function seekSeconds(sec) { if (sec === 0) { seekZeroCount++; positionSeconds = 0 } else positionSeconds = sec }
    function controlQuery(q) { return q }
    function remotePlayerAction(method, path, query) {}
    function cycleRepeat() {}
    function setShuffle(v) {}
    function sendSonosControl(k, v) { return false }
    function sonosPlayMode(r, s) { return "" }
  }

  QtObject {
    id: fakeWords
    property string status: "synced"
    property var lines: [{ time: 1.0, text: "Slow nights" }, { time: 4.5, text: "Bay city" }]
    property int current: 0
    readonly property bool synced: status === "synced"
    readonly property bool sung: status === "synced"
    readonly property bool some: ["synced", "plain", "loading", "idle", "error", "missing"].indexOf(status) >= 0
    readonly property bool waiting: status === "loading" || status === "idle"
    readonly property string line: synced && current >= 0 && current < lines.length ? lines[current].text : ""
    function now() { return 2.0 }
    function again() {}
    function seekTo(i) {}
  }

  QtObject {
    id: fakeModel
    property var service: fakeService
    property var words: fakeWords
    property bool active: true
    property bool playing: true
    property bool stageFull: false
    property string title: "Slow Nights"
    property string hint: ""
    function openMenu(from, fn) {}
    function installLyrics() {}
  }

  SkinMod.WinampToggles {
    id: toggles
    service: fakeService
  }

  SkinMod.WinampDeck {
    id: deck
    unit: 1.6
    repeatMode: toggles.shownRepeatMode
    shuffleOn: toggles.shownShuffle
  }

  SkinMod.WinampStageModule {
    id: stage
    visible: true
    width: 560
    height: 340
    unit: 1.6
    model: fakeModel
  }

  function snapshot() {
    return {
      status: fakeWords.status,
      title: fakeModel.title,
      wish: stage.wish,
      mode: stage.mode,
      picture: stage.picture,
      canLyrics: stage.can("lyrics"),
      canKaraoke: stage.can("lyrics-vis"),
      canVis: stage.can("vis"),
      karaokeVisible: stage.karaoke.visible,
      viewVisible: stage.view.visible,
      visualVisible: stage.visual.visible,
      shaded: stage.shaded,
      full: stage.full,
      width: stage.width,
      shownRepeat: toggles.shownRepeatMode,
      actualRepeat: toggles.actualRepeatMode,
      pendingRepeat: toggles.pendingRepeat,
      shownShuffle: toggles.shownShuffle,
      actualShuffle: toggles.actualShuffle,
      pendingShuffle: toggles.pendingShuffle,
      localRepeatActive: SkinMod.WinampRepeat.active,
      seekZeroCount: fakeService.seekZeroCount,
      playbackRefreshes: fakeService.playbackRefreshes,
      ledInkLum: 0.2126 * deck.ledInk.r + 0.7152 * deck.ledInk.g + 0.0722 * deck.ledInk.b
    }
  }

  function applyAction(req) {
    var op = req.op
    if (op === "reset") {
      SkinMod.Skin.setWinamp({ winampStageMode: "vis", winampStageVis: "milkdrop", winampShadeStage: false })
      fakeModel.stageFull = false
      fakeModel.title = "Slow Nights"
      fakeWords.status = "synced"
      fakeWords.lines = [{ time: 1.0, text: "Slow nights" }, { time: 4.5, text: "Bay city" }]
      stage.width = 560
      fakeService.playing = false
      fakeService.currentTrackId = ""
      fakeService.title = ""
      fakeService.positionSeconds = 0
      fakeService.lengthSeconds = 240
      fakeService.playbackRefreshes = 0
      fakeService.seekZeroCount = 0
      fakeService.remotePlayback = { repeatMode: "off", shuffle: false }
      SkinMod.WinampRepeat.disable()
      toggles.forget()
      return { reset: true }
    }
    if (op === "radio_repeat_loop") {
      // Simulate single-track / radio context (type === "track"): cycleRepeat -> local Repeat-One -> end-of-track seek(0) -> cycleRepeat off
      SkinMod.WinampRepeat.disable()
      fakeService.seekZeroCount = 0
      fakeService.playing = true
      fakeService.currentTrackId = "3L6NvwR3frgwTZth9z6ZQq"
      fakeService.lengthSeconds = 240
      fakeService.positionSeconds = 20
      fakeService.remotePlayback = { repeatMode: "off", shuffle: true, contextType: "track" }
      toggles.cycleRepeat()
      var onState = toggles.shownRepeatMode
      var activeOn = SkinMod.WinampRepeat.active
      // Advance near end of track and tick
      fakeService.positionSeconds = 239.2
      SkinMod.WinampRepeat.tick()
      var seeks = fakeService.seekZeroCount
      // Now flip repeat back off
      toggles.cycleRepeat()
      return { onState: onState, activeOn: activeOn, seeks: seeks, offState: toggles.shownRepeatMode, activeOff: SkinMod.WinampRepeat.active }
    }
    if (op === "op_failed_restricted") {
      if (!root.plantBug) fakeService.operationFailed("403 Forbidden: Player command failed: Restriction violated")
      return { localActive: SkinMod.WinampRepeat.active, shownRepeat: toggles.shownRepeatMode }
    }
    if (op === "cold_wake") {
      fakeService.remotePlayback = null
      fakeService.playing = false
      fakeService.currentTrackId = ""
      fakeService.playing = true
      fakeService.currentTrackId = "6PAZ63pinOhTaCHYZXcEuD"
      toggles.syncSoon()
      // Simulate Spotify Connect restoring track-repeat on wakeup once loadPlaybackState runs
      fakeService.loadPlaybackState()
      fakeService.remotePlayback = { repeatMode: req.restoredRepeat || "track", shuffle: true }
      return { actualRepeat: toggles.actualRepeatMode, refreshes: fakeService.playbackRefreshes }
    }
    if (op === "set_lyrics") {
      fakeModel.title = req.noTrack ? "" : "Track"
      fakeWords.status = req.status
      if (req.status === "synced") fakeWords.lines = [{ time: 1.0, text: "Slow nights" }, { time: 4.5, text: "Bay city" }]
      else if (req.status === "plain") fakeWords.lines = [{ time: -1, text: "Plain line one" }, { time: -1, text: "Plain line two" }]
      else fakeWords.lines = []
      return { status: fakeWords.status }
    }
    if (op === "pick") {
      if (stage.can(req.mode)) stage.pick(req.mode)
      return { mode: stage.mode, wish: stage.wish, allowed: stage.can(req.mode) }
    }
    if (op === "show_vis") {
      stage.show(req.picture)
      return { mode: stage.mode, wish: stage.wish, picture: stage.picture }
    }
    if (op === "turn_vis") {
      stage.turn(req.way)
      return { mode: stage.mode, wish: stage.wish, picture: stage.picture }
    }
    if (op === "resize") {
      stage.width = req.width
      return { width: stage.width }
    }
    if (op === "toggle_shade") {
      SkinMod.Skin.setWinamp({ winampShadeStage: !SkinMod.Skin.winampShadeStage })
      return { shaded: stage.shaded }
    }
    if (op === "toggle_full") {
      fakeModel.stageFull = !fakeModel.stageFull
      return { full: stage.full }
    }
    if (op === "cycle_repeat") {
      toggles.cycleRepeat()
      return { shownRepeat: toggles.shownRepeatMode }
    }
    if (op === "toggle_shuffle") {
      toggles.toggleShuffle()
      return { shownShuffle: toggles.shownShuffle }
    }
    if (op === "remote_confirm") {
      fakeService.remotePlayback = {
        repeatMode: req.repeatMode !== undefined ? req.repeatMode : fakeService.remotePlayback.repeatMode,
        shuffle: req.shuffle !== undefined ? req.shuffle : fakeService.remotePlayback.shuffle
      }
      return { actualRepeat: toggles.actualRepeatMode, actualShuffle: toggles.actualShuffle }
    }
    if (op === "op_failed") {
      if (!root.plantBug) fakeService.operationFailed("network error")
      return { rolledBack: !root.plantBug }
    }
    if (op === "observe") {
      return snapshot()
    }
    return { unknown: op }
  }

  // Bidirectional Unix-socket bridge using one tiny Python helper (deadlock-free, ~1ms/op)
  Process {
    id: bridge
    running: root.sockPath !== ""
    stdinEnabled: true
    command: ["python3", "-u", "-c",
      "import socket, sys, threading\ns = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)\ns.connect(sys.argv[1])\ndef pump_in():\n  f = s.makefile('r', encoding='utf-8')\n  for line in f:\n    sys.stdout.write(line); sys.stdout.flush()\nt = threading.Thread(target=pump_in, daemon=True); t.start()\nfor line in sys.stdin:\n  s.sendall(line.encode('utf-8'))\n",
      root.sockPath]
    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = line.trim()
        if (!trimmed) return
        if (trimmed === "__QUIT__") { Qt.quit(); return }
        var req = null
        try { req = JSON.parse(trimmed) } catch (e) { return }
        var reply = root.applyAction(req)
        var snap = root.snapshot()
        bridge.write(JSON.stringify({ ok: true, reply: reply, snap: snap }) + "\n")
      }
    }
  }

  Component.onCompleted: {
    SkinMod.Skin.setWinamp({ winampStageMode: "vis", winampStageVis: "milkdrop", winampShadeStage: false })
  }
}
