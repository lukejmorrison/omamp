import QtQuick
import "."

// How far something must move to stand on whole screen pixels. A window's size in units is
// seldom a whole number of screen pixels, so what is centered or held by the right or the
// bottom edge lands between two, and pixel art drawn there comes out with uneven dots.
// Only a pixel skin (`pixel`) is settled. Looked at after each frame, when the layout is done.
Item {
  id: root
  property Item of: parent
  // The item carries the shift itself, so it is not counted when measuring.
  property bool carried: false
  property real dx: 0
  property real dy: 0
  // The same for the far corner.
  property real farX: 0
  property real farY: 0
  readonly property bool on: Skin.crisp && visible
  function off(at) { const n = at * Skin.dpr; return (Math.floor(n + 0.51) - n) / Skin.dpr }
  function differs(a, b) { return Math.abs(a - b) > 0.002 }
  function look() {
    const at = of.mapToItem(null, 0, 0)
    const x = off(at.x - (carried ? dx : 0)), y = off(at.y - (carried ? dy : 0))
    if (differs(x, dx)) dx = x
    if (differs(y, dy)) dy = y
    if (carried) return
    const fx = off(at.x + of.width), fy = off(at.y + of.height)
    if (differs(fx, farX)) farX = fx
    if (differs(fy, farY)) farY = fy
  }
  Connections {
    target: root.on ? root.Window.window : null
    function onFrameSwapped() { root.look() }
  }
}
