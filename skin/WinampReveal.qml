import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// Says when a window that has just opened may be seen. A new window is first a small stand-in at a
// whole-number scale; its real size and scale (1.6, say) come a moment later, and what is painted
// before that jumps. So its parts stay clear until both are known: `settled` is the time to lay them
// out, `revealed`, one turn later, the time to show them. It also keeps Skin.dpr at the true scale.
Item {
  id: root
  property var window: null
  property bool shown: false
  // The window covers its screen; any other may be given its size by the desktop.
  property bool whole: false
  property bool settled: false
  property bool revealed: false
  readonly property string place: window && window.screen ? String(window.screen.name) : ""
  readonly property bool up: shown && !!window && window.backingWindowVisible
  readonly property real scale_: window ? window.devicePixelRatio : 0
  readonly property real wide: window ? window.width : 0
  readonly property real high: window ? window.height : 0
  // What the desktop says the scale is, or what an earlier window found out; 0 when nobody knows.
  readonly property real told: {
    var all = Hyprland.monitors ? Hyprland.monitors.values : []
    for (var i = 0; i < all.length; i++) if (all[i].name === place && all[i].scale > 0) return all[i].scale
    return Skin.scales[place] || 0
  }
  readonly property bool onHyprland: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
  readonly property bool scaled: up && told > 0 && same(scale_, told)
  readonly property bool sized: up && wide >= 50 && high >= 50
    && (!whole || !!window.screen && wide === window.screen.width && high === window.screen.height)
  visible: false
  function same(a, b) { return Math.round(a * 120) === Math.round(b * 120) }

  onUpChanged: {
    if (up) { look(); return }
    settled = false
    revealed = false
    still.stop()
    patience.stop()
  }
  onShownChanged: ahead()
  onToldChanged: { if (!settled) ahead(); look() }
  onSizedChanged: look()
  onWideChanged: look()
  onHighChanged: look()
  onScale_Changed: look()
  Component.onCompleted: { ahead(); look() }
  // The parts are made at the right scale from the start when it is known.
  function ahead() {
    if (!shown || up) return
    if (onHyprland) Hyprland.refreshMonitors()
    if (told > 0) Skin.dpr = told
  }
  function look() {
    if (!up) return
    if (settled) {
      if (same(scale_, Skin.dpr)) moved.stop()
      // A whole-number scale reads 1 for a moment after the first frame; only one that stays is true.
      else if (scaled) take()
      else moved.restart()
      return
    }
    if (!patience.running) patience.start()
    var last = Skin.tileSize
    if (scaled && sized && (whole || last && last[0] === wide && last[1] === high)) soon.start()
    else if (sized && (scaled || told === 0)) still.restart()
  }
  function take() { Skin.dpr = scale_; Skin.learnScale(place, scale_) }
  function finish() {
    if (!up || settled) return
    if (wide < 50 || high < 50) { patience.restart(); return }
    still.stop()
    patience.stop()
    take()
    if (!whole) Skin.tileSize = [wide, high]
    settled = true
    next.start()
  }
  // Not from inside a change: what hangs on the size may not have followed yet.
  Timer { id: soon; interval: 0; onTriggered: root.finish() }
  // Size and scale have not changed for a moment.
  Timer { id: still; interval: 50; onTriggered: root.finish() }
  // Never keep a window clear for longer, whatever was missed.
  Timer { id: patience; interval: 250; onTriggered: root.finish() }
  Timer { id: next; interval: 0; onTriggered: root.revealed = root.settled }
  Timer { id: moved; interval: 100; onTriggered: if (root.up) { root.take(); if (root.onHyprland) Hyprland.refreshMonitors() } }
}
