pragma Singleton
import QtQuick

// Local Repeat-One loop for contexts where Spotify's Web API forbids PUT /me/player/repeat
// (such as single-track / track-radio contexts). Lives as a singleton bound by BarWidget so
// looping keeps working even when the Winamp window is closed or switched to the mini player.
// Turning it off leaves Spotify's recommended queue untouched.
QtObject {
  id: root
  property var service: null
  property bool active: false
  property string lockedKey: ""
  property real basePos: 0
  property double baseAt: 0
  property double lastSeekAt: 0

  readonly property bool playing: !!service && service.playing === true
  readonly property real toldPos: service ? (Number(service.positionSeconds) || 0) : 0
  readonly property real lengthSec: service ? (Number(service.lengthSeconds) || 0) : 0
  readonly property string trackKey: trackKeyOf(service)

  function trackKeyOf(s) {
    return s ? String(s.currentTrackId || s.currentUri || s.title || "") : ""
  }
  function nowPos() {
    return Math.max(0, basePos + (playing && baseAt > 0 ? (Date.now() - baseAt) / 1000 : 0))
  }
  function enable(svc) {
    if (svc) service = svc
    lockedKey = trackKeyOf(service)
    basePos = service ? (Number(service.positionSeconds) || 0) : 0
    baseAt = Date.now()
    lastSeekAt = 0
    active = true
  }
  function disable() {
    active = false
    lockedKey = ""
    lastSeekAt = 0
  }
  function tick() {
    if (!active || !service || !playing || lengthSec < 5) return
    var currentKey = trackKeyOf(service)
    if (lockedKey !== "" && currentKey !== "" && currentKey !== lockedKey) {
      disable()
      return
    }
    var pos = nowPos()
    var now = Date.now()
    if (pos >= lengthSec - 1.15 && pos >= 2.0 && (now - lastSeekAt) >= 4000) {
      lastSeekAt = now
      basePos = 0
      baseAt = now
      if (typeof service.seekSeconds === "function") service.seekSeconds(0)
    }
  }

  onToldPosChanged: { basePos = toldPos; baseAt = Date.now() }
  onPlayingChanged: { basePos = toldPos; baseAt = Date.now() }
  onTrackKeyChanged: {
    // Switching tracks (Next/Prev/clicking another song) cancels local Repeat-One cleanly.
    if (active && lockedKey !== "" && trackKey !== "" && trackKey !== lockedKey) disable()
  }

  readonly property Timer watch: Timer {
    interval: 350
    repeat: true
    running: root.active && root.playing && root.lengthSec >= 5
    onTriggered: root.tick()
  }
}
