import QtQuick
import "."

// The three small keys at the right end of a pixel skin's title bar (`titleKeys` on the tray or
// on a frame: { side, top, step, size } in picture pixels; art `w-min`, `w-shade`, `w-close`).
// They work: the first and the last put the window away, the middle one swaps players.
Item {
  id: root
  property var spec: null
  signal away()
  signal swap()
  readonly property real a: Skin.artUnit
  anchors.fill: parent
  Repeater {
    model: root.spec ? ["min", "shade", "close"] : []
    PixelArt {
      required property string modelData
      required property int index
      // In a skin cut from a .wsz, `w-shade` is the whole rolled-up strip, so the key at rest is `w-shade-key`.
      source: Skin.modeArt("w-" + modelData + (area.pressed && area.containsMouse ? "-down"
        : Skin.wszDeck && modelData === "shade" ? "-key" : ""))
      x: root.width - (root.spec.side + (2 - index) * root.spec.step) * root.a
      y: root.spec.top * root.a
      MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -Math.floor((root.spec.step - root.spec.size) / 2) * root.a
        hoverEnabled: true
        onClicked: if (parent.modelData === "shade") root.swap(); else root.away()
      }
    }
  }
}
