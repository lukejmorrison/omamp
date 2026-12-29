import QtQuick
import QtQuick.Shapes
import "."

// A smooth skin's square seek bar (`gauge: "trough"`): a sunk trough with a glossy
// progress bar in it. The level bar is a wedge that grows from left to right and is
// filled up to the handle. Like Gauge it only draws.
Item {
  id: root
  property real progress: 0
  property bool level: false
  readonly property real u: Skin.u
  readonly property real grip: Skin.grip
  readonly property real at: Math.max(0, Math.min(1, progress)) * (width - grip) + grip / 2
  readonly property var tones: (level ? Skin.p.level : Skin.p.fill) || []
  readonly property real middle: Math.round(height / 2 / u) * u
  function tone(i) { return tones.length ? tones[Math.min(i, tones.length - 1)] : "transparent" }

  Rectangle {
    visible: !root.level
    width: parent.width
    height: 10 * root.u
    y: root.middle - height / 2
    color: Skin.p.track || "transparent"
    border.width: root.u
    border.color: Skin.p.trackLine || "transparent"
    // The trough's own shade, along its top edge.
    Rectangle { x: root.u; y: root.u; width: parent.width - 2 * root.u; height: root.u; color: Skin.p.trackShade || "transparent" }
    Rectangle {
      x: 2 * root.u
      y: 2 * root.u
      width: Math.max(0, root.at - x)
      height: 6 * root.u
      gradient: Gradient {
        GradientStop { position: 0; color: root.tone(0) }
        GradientStop { position: 0.45; color: root.tone(1) }
        GradientStop { position: 0.5; color: root.tone(2) }
        GradientStop { position: 1; color: root.tone(3) }
      }
    }
  }
  component Wedge: Shape {
    property color line
    property var from: null
    property bool full: false
    width: root.width
    height: root.height
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: root.u
      strokeColor: line
      joinStyle: ShapePath.MiterJoin
      fillGradient: LinearGradient {
        y1: root.middle - 7 * root.u
        y2: root.middle + 6 * root.u
        GradientStop { position: 0; color: full ? root.tone(0) : Skin.p.track }
        GradientStop { position: 0.55; color: full ? root.tone(2) : Skin.p.track }
        GradientStop { position: 1; color: full ? root.tone(3) : Skin.p.trackShade || Skin.p.track }
      }
      startX: root.u / 2; startY: root.middle + 5.5 * root.u
      PathLine { x: root.u / 2; y: root.middle + 3 * root.u }
      PathLine { x: root.width - root.u / 2; y: root.middle - 6.5 * root.u }
      PathLine { x: root.width - root.u / 2; y: root.middle + 5.5 * root.u }
      PathLine { x: root.u / 2; y: root.middle + 5.5 * root.u }
    }
  }
  Loader {
    active: root.level
    sourceComponent: Item {
      Wedge { line: Skin.p.trackLine }
      Item { width: root.progress > 0 ? root.at : 0; height: root.height; clip: true; Wedge { line: root.tone(4); full: true } }
    }
  }
  Image {
    source: Skin.art(root.level && Skin.p.levelKnob || Skin.p.knob)
    width: 22 * root.u
    height: width
    x: root.at - width / 2
    y: root.middle - height / 2
  }
}
