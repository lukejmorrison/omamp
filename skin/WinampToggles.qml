import QtQuick
import "."

// Shuffle and repeat, as the keys of a .wsz deck show and turn them. The local player cannot
// always say or change them; Spotify itself can, so it is asked then. On single-track / track-radio
// contexts where Spotify forbids PUT /me/player/repeat (403 Restriction violated), Repeat-One falls
// back to WinampRepeat's local loop so looping still works and turning it off resumes Spotify's
// recommended queue untouched.
Item {
  id: root
  property var service: null
  readonly property bool local: !!service && !service.useRemotePlayback && service.hasLocalPlayer === true && !!service.activePlayer
  readonly property bool localLoopOk: local && service.activePlayer.loopSupported === true
  readonly property bool localShuffleOk: local && service.activePlayer.shuffleSupported === true
  readonly property var told: service ? service.remotePlayback : null
  readonly property bool playing: !!service && service.playing === true
  readonly property string trackKey: service ? String(service.currentTrackId || service.title || "") : ""
  readonly property bool radioContext: !!told && (
    told.contextType === "track"
    || !!(told.disallows && (told.disallows.toggling_repeat_context === true || told.disallows.toggling_repeat_track === true))
  )
  readonly property bool localRepeatActive: WinampRepeat.active && (!WinampRepeat.service || WinampRepeat.service === service)
  readonly property string nativeRepeatMode: !service ? "off"
    : String(!localLoopOk && told && told.repeatMode || service.repeatMode || "off")
  // A queue with songs from more than Spotify keeps its own (WinampEngine).
  readonly property bool mixed: WinampEngine.session
  readonly property string actualRepeatMode: mixed ? WinampEngine.repeatMode : localRepeatActive ? "track" : nativeRepeatMode
  readonly property bool actualShuffle: mixed ? WinampEngine.shuffle : !service ? false
    : !localShuffleOk && told ? told.shuffle === true : service.shuffle === true

  property string pendingRepeat: ""
  property int pendingShuffle: -1
  property int syncStep: 0
  readonly property string shownRepeatMode: pendingRepeat || actualRepeatMode
  readonly property bool shownShuffle: pendingShuffle < 0 ? actualShuffle : pendingShuffle === 1
  // Only news settles a press: the old answer may still be on its way.
  onNativeRepeatModeChanged: {
    if (nativeRepeatMode !== "off" && localRepeatActive) WinampRepeat.disable()
  }
  onActualRepeatModeChanged: if (actualRepeatMode === pendingRepeat) pendingRepeat = ""
  onActualShuffleChanged: if (actualShuffle === (pendingShuffle === 1)) pendingShuffle = -1
  onServiceChanged: { forget(); if (service && !told) syncSoon() }
  onPlayingChanged: if (playing) syncSoon()
  onTrackKeyChanged: if (trackKey !== "" && (playing || !told)) syncSoon()
  Component.onCompleted: if (service && !told) syncSoon()
  function forget() { pendingRepeat = ""; pendingShuffle = -1 }
  // Cold wake-up on Spotify Connect / Soloist can restore the previous session's repeat/shuffle
  // a moment after playback starts; re-read /me/player once it settles so the deck never stays stale.
  function syncSoon() {
    if (!service || typeof service.loadPlaybackState !== "function" || service.accountConnected === false) return
    syncStep = 0
    syncWait.interval = 900
    syncWait.restart()
  }
  Timer {
    id: syncWait
    repeat: false
    onTriggered: {
      if (!root.service || typeof root.service.loadPlaybackState !== "function") return
      root.service.loadPlaybackState()
      if (root.syncStep === 0) {
        root.syncStep = 1
        interval = 2200
        restart()
      }
    }
  }
  Timer { id: repeatWait; interval: 3500; onTriggered: root.pendingRepeat = "" }
  Timer { id: shuffleWait; interval: 3500; onTriggered: root.pendingShuffle = -1 }
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onOperationFailed(reason) {
      var triedRepeat = root.pendingRepeat
      var restricted = /restriction violated/i.test(String(reason || ""))
      root.forget()
      // If Spotify forbids native repeat on this context, smoothly fall back to local Repeat-One.
      if (restricted && (triedRepeat === "context" || triedRepeat === "track") && root.service && !root.localLoopOk && root.service.sonosControlAvailable !== true) {
        WinampRepeat.enable(root.service)
      }
    }
  }

  // A Sonos speaker takes both in one command of its own, never through Spotify.
  function speaker() {
    if (service.sonosControlAvailable !== true) return false
    return service.sendSonosControl("mode", service.sonosPlayMode(shownRepeatMode, shownShuffle))
  }
  function cycleRepeat() {
    if (mixed) { forget(); WinampEngine.cycleRepeat(); return }
    if (!service) return
    // Local Repeat-One toggles cleanly off so Spotify's recommended queue resumes untouched.
    if (localRepeatActive) {
      pendingRepeat = ""
      repeatWait.stop()
      WinampRepeat.disable()
      return
    }
    // Single-track / track-radio context: Spotify rejects repeat=context & repeat=track with 403,
    // so toggle Repeat-One locally (off <-> track) with zero error flash.
    if (!localLoopOk && service.sonosControlAvailable !== true && radioContext && actualRepeatMode === "off") {
      pendingRepeat = ""
      repeatWait.stop()
      WinampRepeat.enable(service)
      return
    }
    var next = shownRepeatMode === "off" ? "context" : shownRepeatMode === "context" ? "track" : "off"
    pendingRepeat = next
    repeatWait.restart()
    if (localLoopOk) service.cycleRepeat()
    else if (!speaker()) service.remotePlayerAction("PUT", "/me/player/repeat", service.controlQuery({ state: next }))
  }
  function toggleShuffle() {
    if (mixed) { forget(); WinampEngine.setShuffle(!WinampEngine.shuffle); return }
    if (!service) return
    var next = !shownShuffle
    pendingShuffle = next ? 1 : 0
    shuffleWait.restart()
    if (localShuffleOk) service.setShuffle(next)
    else if (!speaker()) service.remotePlayerAction("PUT", "/me/player/shuffle", service.controlQuery({ state: next ? "true" : "false" }))
  }
}
