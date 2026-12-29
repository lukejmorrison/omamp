import QtQuick
import "."

// A skin's own scroll handle in a groove at the right of its lists (`frames.list.groove`,
// art `groove` and `thumb`). It is there all the time and rests when all songs fit.
Item {
  id: root
  property var list: null
  readonly property real span: list ? Math.max(1, list.contentHeight) : 1
  readonly property real room: list ? Math.max(0, span - list.height) : 0
  readonly property real size: Math.max(22 * Skin.u, Math.min(height - 2 * Skin.u, (height - 2 * Skin.u) * (list ? list.height / span : 1)))
  readonly property real way: Math.max(0, height - 2 * Skin.u - size)

  NineSlice { anchors.fill: parent; art: Skin.mode + "-groove"; slice: 2 }
  NineSlice {
    visible: root.room > 1
    x: Skin.u
    width: parent.width - 2 * Skin.u
    height: Math.round(root.size / Skin.u) * Skin.u
    y: Skin.u + (root.room > 0 ? Math.max(0, Math.min(1, (root.list.contentY - root.list.originY) / root.room)) * root.way : 0)
    art: Skin.mode + "-thumb"
    slice: 5
  }
  MouseArea {
    anchors.fill: parent
    enabled: root.room > 1
    preventStealing: true
    function go(y) {
      if (root.way <= 0) return
      root.list.cancelFlick()
      root.list.contentY = root.list.originY + Math.max(0, Math.min(1, (y - root.size / 2) / root.way)) * root.room
    }
    onPressed: function(mouse) { go(mouse.y) }
    onPositionChanged: function(mouse) { go(mouse.y) }
  }
}
