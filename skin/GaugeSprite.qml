import QtQuick
import "."

// A pixel skin's sliders, made of its own pictures only (`gauge: "sprite"`). The seek bar is
// art `seek` with the handle `knob`. The level is art `level` up to the handle, every color it
// has passed, and `levelrest` beyond it. A handle that is held has a face of its own
// (`knobdown`, `orbdown`). Like Gauge it only draws.
Item {
  id: root
  property real progress: 0
  property bool level: false
  property bool held: false
  readonly property real a: Skin.artUnit
  readonly property real grip: level ? Skin.grip : Skin.gripOn(width)
  readonly property real at: Math.round(Math.max(0, Math.min(1, progress)) * Math.max(0, width - grip) / a) * a
  readonly property real high: (level ? Skin.pack.levelHigh || 6 : Skin.pack.seekHigh || 10) * a
  readonly property real rest: Math.round((height - high) / 2 / Skin.u) * Skin.u

  NineSlice {
    y: root.rest
    width: parent.width
    height: root.high
    art: Skin.mode + (root.level ? "-levelrest" : "-seek")
    slice: 2
    sliceLeft: 4
    sliceRight: 5
  }
  Item {
    visible: root.level
    y: root.rest
    width: root.at + Math.floor(root.grip / 2 / root.a) * root.a
    height: root.high
    clip: true
    NineSlice {
      width: root.width
      height: root.high
      art: root.level ? Skin.mode + "-level" : ""
      slice: 2
      sliceLeft: 4
      sliceRight: 5
    }
  }
  NineSlice {
    width: root.grip
    height: (root.level ? Skin.pack.gripHigh || 11 : Skin.pack.seekHigh || 10) * root.a
    x: root.at
    y: root.rest + Math.round((root.high - height) / 2 / root.a) * root.a
    art: Skin.mode + (root.level ? "-orb" : "-knob") + (root.held ? "down" : "")
    slice: 4
  }
}
