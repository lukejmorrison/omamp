import QtQuick
import "."

// One of the skin's named frames, with an optional head bar inside its top edge.
Item {
  id: root
  property string name: "menu"
  property real bar: 0
  property string title: ""
  property bool settled: true
  readonly property var spec: Skin.frame(name)
  readonly property var cut: spec.slice || [6, 6, 6, 6]
  // A frame with a thin edge can ask for a deeper bar, so its words still sit in the middle.
  readonly property real deep: bar > 0 ? bar + (spec.barMore || 0) * Skin.u : 0
  readonly property real edge: (spec.edge || 0) * Skin.u

  Rectangle {
    visible: !!root.spec.fill
    anchors.fill: parent
    anchors.margins: (root.spec.inset || 4) * Skin.u
    radius: (root.spec.fillRound || 0) * Skin.u
    color: root.spec.fill && Skin.p[root.spec.fill] || "transparent"
  }
  NineSlice {
    visible: root.bar > 0
    settled: root.settled
    x: root.edge
    y: root.edge
    width: parent.width - 2 * root.edge
    height: root.deep
    art: Skin.mode + "-bar"
    slice: Skin.slice("bar", 1)
    sliceBottom: 2
    Image {
      source: root.bar > 0 ? Skin.art("mark") : ""
      smooth: Skin.soft
      x: (Skin.crisp ? 2 : 5) * Skin.u
      y: Math.round((root.deep / Skin.u - 1 - (Skin.crisp ? height / Skin.u : implicitHeight / Skin.artScale)) / 2) * Skin.u
      width: implicitWidth * Skin.artUnit
      height: implicitHeight * Skin.artUnit
      Settle { id: markAt; carried: true }
      transform: Translate { x: markAt.dx; y: markAt.dy }
    }
    Text {
      visible: root.title !== ""
      x: 18 * Skin.u
      y: Math.round((root.deep / Skin.u - 17) / 2) * Skin.u
      text: root.title
      color: Skin.p.barInk
      skinShadow: Skin.p.barShadow
      font.family: Skin.family
      font.pixelSize: Style.textSize
    }
    // A bar can carry a trim where its words end (`barTrim`: how far from the left and the right).
    Loader {
      active: root.bar > 0 && !!root.spec.barTrim && parent.width > (root.spec.barTrim[0] + root.spec.barTrim[1] + 24) * Skin.u
      x: active ? root.spec.barTrim[0] * Skin.u : 0
      width: active ? parent.width - x - root.spec.barTrim[1] * Skin.u : 0
      height: Skin.crisp ? (root.spec.trimHigh || 7) * Skin.artUnit : 10 * Skin.u
      y: Math.round((root.deep / Skin.u - 11) / 2) * Skin.u
      sourceComponent: NineSlice { art: Skin.mode + "-trim"; slice: 4 }
    }
  }
  NineSlice {
    settled: root.settled
    anchors.fill: parent
    // Room in the art outside the frame, for a glow or a hard shadow.
    anchors.margins: -(root.spec.bleed || 0) * Skin.u
    art: (root.spec.shared ? "" : Skin.mode + "-") + root.spec.art
    tile: root.spec.tile === true
    sliceTop: root.cut[0]
    sliceRight: root.cut[1]
    sliceBottom: root.cut[2]
    sliceLeft: root.cut[3]
  }
  // A pixel skin's frame can carry the trim beside its words (`trimAt`: how far from the left and the right).
  Loader {
    active: Skin.crisp && !!root.spec.trimAt && root.width > (root.spec.trimAt[0] + root.spec.trimAt[1] + 12) * Skin.u
    x: active ? root.spec.trimAt[0] * Skin.u : 0
    width: active ? root.width - x - root.spec.trimAt[1] * Skin.u : 0
    height: 7 * Skin.artUnit
    y: Math.round((root.height - height) / 2 / Skin.u) * Skin.u
    sourceComponent: NineSlice { art: Skin.mode + "-trim"; slice: 3 }
  }
  Loader {
    anchors.fill: parent
    active: !!root.spec.crest
    sourceComponent: Item { Crest { spec: root.spec.crest } }
  }
}
