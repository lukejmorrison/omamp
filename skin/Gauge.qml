import QtQuick
import "."

// The skin's seek and volume bar: a dark trough, a fill of three rows and a
// handle. It only draws; the slider under it keeps the pointer, the keyboard and
// the value. It is drawn at two art pixels to one, on the same grid as the moves.
Item {
  id: root
  property real progress: 0
  // The level bar: its own fill colors and the emblem to its left.
  property bool level: false
  readonly property real g: 2 * Skin.u
  readonly property real grip: 12 * Skin.u
  readonly property real at: Math.round(Math.max(0, Math.min(1, progress)) * (width - grip) / Skin.u) * Skin.u
  readonly property var rows: (level ? Skin.p.level : Skin.p.fill) || []
  height: 8 * g

  NineSlice { anchors.fill: parent; unit: root.g; art: Skin.mode + "-well"; slice: 2; sliceBottom: 3 }
  Image {
    visible: root.level
    source: root.level ? Skin.modeArt("hp") : ""
    smooth: false
    x: -13 * root.g
    width: 14 * root.g
    height: 7 * root.g
  }
  Repeater {
    model: root.rows
    Rectangle {
      required property string modelData
      required property int index
      x: 2 * root.g
      y: (2 + index) * root.g
      width: Math.max(0, root.at + root.grip / 2 - x)
      height: root.g
      color: modelData
    }
  }
  // Optional bubbles over the fill, one small tile repeated.
  Item {
    visible: !!Skin.p.fizz
    x: 2 * root.g
    y: 2 * root.g
    width: Math.floor(Math.max(0, root.at + root.grip / 2 - x) / root.g) * root.g
    height: 3 * root.g
    clip: true
    Image {
      width: Math.ceil(root.width / root.g)
      height: 3
      scale: root.g
      transformOrigin: Item.TopLeft
      source: Skin.p.fizz ? Skin.art(Skin.p.fizz) : ""
      fillMode: Image.Tile
      horizontalAlignment: Image.AlignLeft
      verticalAlignment: Image.AlignTop
      smooth: false
    }
  }
  NineSlice {
    x: root.at
    y: -2 * Skin.u
    width: root.grip
    height: 18 * Skin.u
    art: Skin.p.knob || "thumb"
    slice: 5
    sliceTop: 7
    sliceBottom: 7
  }
}
