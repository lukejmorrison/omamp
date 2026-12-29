import QtQuick
import "."

// The list a key of a .wsz window opens. `spec`: { items(), x, y, up, right }, x and y on
// the window. An item is { text, act, on, off } or null for a line between groups. The
// list is asked for again while it is open, so devices found late still turn up.
Item {
  id: root
  property var spec: null
  property real unit: 1
  property int cursor: -1
  readonly property bool shown: spec !== null
  readonly property var items: spec ? spec.items() : []
  readonly property real rowHigh: Skin.wpx(26)
  readonly property real lineHigh: Skin.wpx(9)
  readonly property real edge: Math.round(6 * unit * Skin.dpr) / Skin.dpr
  property real widest: 0
  readonly property real tall: {
    var h = 0
    for (var i = 0; i < items.length; i++) h += items[i] ? rowHigh : lineHigh
    return h
  }
  signal done()
  visible: shown
  onSpecChanged: { cursor = -1; list.contentY = 0; widest = 0 }

  function choose(index) {
    var item = items[index]
    if (!item || item.off) return
    root.done()
    if (item.act) item.act()
  }
  function key(event) {
    if (!shown) return false
    if (event.key === Qt.Key_Escape) { root.done(); return true }
    var step = event.key === Qt.Key_Down ? 1 : event.key === Qt.Key_Up ? -1 : 0
    if (step) {
      for (var n = 0, i = cursor; n < items.length; n++) {
        i = i < 0 && step < 0 ? items.length - 1 : (i + step + items.length) % items.length
        if (items[i] && !items[i].off) { cursor = i; break }
      }
      list.positionViewAtIndex(cursor, ListView.Contain)
      return true
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
      if (cursor >= 0) choose(cursor)
      return true
    }
    // Nothing behind an open list answers.
    return [Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta].indexOf(event.key) < 0
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: root.done()
    onWheel: function(wheel) { wheel.accepted = true }
  }
  Item {
    id: card
    readonly property string cursorRole: "normal"
    width: Math.min(root.width, Math.max(Skin.wpx(192), Math.ceil(root.widest) + Skin.wpx(24) + 2 * root.edge))
    height: Math.min(root.height, Skin.wpx(26 * 13), root.tall + 2 * root.edge)
    x: root.spec ? Math.round(Math.max(0, Math.min(root.width - width, root.spec.right ? root.spec.x - width : root.spec.x)) * Skin.dpr) / Skin.dpr : 0
    y: {
      if (!root.spec) return 0
      var at = root.spec.up !== undefined && root.spec.up - height >= 0 ? root.spec.up - height : root.spec.y
      return Math.round(Math.max(0, Math.min(root.height - height, at)) * Skin.dpr) / Skin.dpr
    }
    MouseArea { anchors.fill: parent; onWheel: function(wheel) { wheel.accepted = true } }
    Rectangle { anchors.fill: parent; anchors.margins: root.edge / 2; color: Skin.worn.list }
    NineSlice { anchors.fill: parent; settled: false; unit: root.unit; art: Skin.wornArt("menu"); slice: 6 }
    Rectangle { anchors.fill: parent; anchors.margins: root.edge; color: Skin.worn.list }
    ListView {
      id: list
      anchors.fill: parent
      anchors.margins: root.edge
      clip: true
      interactive: false
      model: root.items.length
      WinampScroll { list: list; notch: root.rowHigh * 4 }
      delegate: Item {
        id: row
        required property int index
        readonly property var item: root.items[index] || null
        readonly property bool lit: !!item && !item.off && root.cursor === index
        width: list.width
        height: item ? root.rowHigh : root.lineHigh
        Rectangle { visible: !row.item; x: Skin.wpx(6); width: parent.width - 2 * x; height: 1 / Skin.dpr * 2; y: Math.round(parent.height / 2); color: Skin.worn.line }
        Rectangle { anchors.fill: parent; visible: row.lit; color: Skin.worn.sel || Skin.worn.hover }
        WinampLine {
          id: words
          x: Skin.wpx(12)
          width: parent.width - Skin.wpx(20)
          height: parent.height
          text: row.item ? row.item.text : ""
          color: !row.item || row.item.off ? Skin.worn.dim : row.lit ? Skin.worn.nowInk : row.item.on ? Skin.worn.accent : Skin.worn.ink
          onImplicitWidthChanged: root.widest = Math.max(root.widest, Math.min(implicitWidth, Skin.wpx(300)))
          Component.onCompleted: root.widest = Math.max(root.widest, Math.min(implicitWidth, Skin.wpx(300)))
        }
        WinampChevron { visible: !!row.item && row.item.on === true; forward: true; unit: root.unit; x: Skin.wpx(3); y: Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr; color: words.color }
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          enabled: !!row.item
          cursorShape: row.item && !row.item.off ? Qt.PointingHandCursor : Qt.ArrowCursor
          onPositionChanged: root.cursor = row.index
          onClicked: root.choose(row.index)
        }
      }
    }
  }
}
