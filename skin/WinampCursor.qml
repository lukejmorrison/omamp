import QtQuick
import "."

// The pointers a .wsz skin brings along, drawn over everything in a window of the player.
// Which one: the parts under the pointer say so themselves with a `cursorRole`, the innermost
// one counts. Where the skin has none for a part, the computer's own pointer stays.
// It only watches: presses, wheel and drops reach what lies below as if it were not there.
Item {
  id: root
  // Where the parts are looked for.
  property Item scene: parent
  // An item with all of them inside: a watcher beside them would keep the pointer from them.
  property Item watched: parent
  property string role: ""
  property real px: 0
  property real py: 0
  // Set by the first movement after the window opened, so none waits where the last one was.
  property bool seen: false
  readonly property bool held: press.active
  readonly property var spec: Skin.customCursorOn && role !== "" ? Skin.cursorSpec(role) : null
  readonly property bool active: spec !== null && seen && (hover.hovered || held)
  // One picture pixel is a whole number of screen pixels, about as large as the pointer was in 1999.
  readonly property real unit: Math.max(1, Math.round(Skin.dpr)) / Skin.dpr
  readonly property bool open: !!Window.window && Window.window.visible
  onOpenChanged: seen = false
  anchors.fill: parent
  z: 1000000

  function find(item, x, y) {
    var all = item.children, list = []
    for (var i = 0; i < all.length; i++) {
      var one = all[i]
      if (one !== root && one.visible && x >= one.x && y >= one.y && x < one.x + one.width && y < one.y + one.height) list.push(one)
    }
    // The one on top first; of two at one height the later.
    for (var a = list.length - 1; a >= 0; a--) {
      var best = a
      for (var b = a - 1; b >= 0; b--) if (list[b].z > list[best].z) best = b
      var top = list.splice(best, 1)[0]
      // Nothing in a list has a pointer of its own.
      var found = top.contentItem ? "" : find(top, x - top.x, y - top.y)
      if (found !== "") return found
    }
    return item.cursorRole || ""
  }
  function look() {
    if (!Skin.customCursorOn || !scene) { role = ""; return }
    var at = mapToItem(scene, px, py)
    role = at.x >= 0 && at.y >= 0 && at.x < scene.width && at.y < scene.height ? find(scene, at.x, at.y) : ""
  }
  function follow(from, point) {
    var at = from.mapToItem(root, point.x, point.y)
    px = at.x
    py = at.y
    seen = true
    // A slider or a window that is held keeps its pointer, wherever the hand goes.
    if (!held) look()
  }
  // Windows roll up, open and change skins under a pointer that stands still.
  Timer { id: again; interval: 80; onTriggered: if (!root.held) root.look() }
  Connections { target: Skin; function onCursorsChanged() { again.restart() } }

  HoverHandler {
    id: hover
    parent: root.watched
    onPointChanged: if (hovered && !root.held) root.follow(root.watched, point.position)
    onHoveredChanged: if (!hovered && !root.held) root.role = ""
  }
  PointHandler {
    id: press
    target: null
    acceptedButtons: Qt.AllButtons
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onPointChanged: if (active) root.follow(root, point.position)
    onActiveChanged: if (!active) again.restart()
  }

  // On top of everything, so its shape is the one that counts. It takes no press, hover or wheel.
  MouseArea {
    anchors.fill: parent
    visible: root.active
    acceptedButtons: Qt.NoButton
    cursorShape: Qt.BlankCursor
  }
  Item {
    id: picture
    readonly property var spec: root.spec || [0, 0, 0, 0]
    property int step: 0
    readonly property var steps: spec[4] || []
    visible: root.active
    x: Math.round(root.px * Skin.dpr) / Skin.dpr - spec[0] * root.unit
    y: Math.round(root.py * Skin.dpr) / Skin.dpr - spec[1] * root.unit
    width: spec[2] * root.unit
    height: spec[3] * root.unit
    clip: steps.length > 0
    onStepsChanged: step = 0
    Image {
      source: root.spec ? root.spec.art : ""
      x: picture.steps.length ? -picture.steps[Math.min(picture.step, picture.steps.length - 1)][0] * picture.width : 0
      width: implicitWidth * root.unit
      height: implicitHeight * root.unit
      smooth: false
    }
    Timer {
      running: picture.visible && picture.steps.length > 1 && Skin.motion
      repeat: true
      interval: picture.steps.length ? picture.steps[Math.min(picture.step, picture.steps.length - 1)][1] : 1000
      onTriggered: picture.step = (picture.step + 1) % picture.steps.length
    }
  }
}
