import QtQuick
import "."

// The wheel and the touchpad in a list of a .wsz window, as fast as in the rest of the player
// (FastScrollHandler.qml): four times what the pointer reports.
WheelHandler {
  id: root
  property var list: null
  property real speed: 4
  // One notch of a mouse wheel.
  property real notch: Skin.wpx(140)
  signal moved()
  function distance(pixels, angle) { return (Number(pixels) || 0) !== 0 ? pixels * speed : (Number(angle) || 0) / 120 * notch }
  function turn(pixels, angle) {
    var by = distance(pixels, angle)
    if (!list || by === 0) return false
    var low = Number(list.originY) || 0, high = low + Math.max(0, list.contentHeight - list.height)
    list.contentY = Math.round(Math.max(low, Math.min(high, list.contentY - by)) * Skin.dpr) / Skin.dpr
    moved()
    return true
  }
  target: null
  acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
  blocking: true
  onWheel: function(event) { event.accepted = turn(event.pixelDelta.y, event.angleDelta.y) }
}
