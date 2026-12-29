import QtQuick
import "."

// A smooth skin's other seek and volume bar (`gauge: "tube"`): a round-ended groove,
// a flat lit line along it and a round handle. The level bar has four lights beside
// it that come on one by one with the level. Like Gauge it only draws.
Item {
  id: root
  property real progress: 0
  property bool level: false
  readonly property real u: Skin.u
  readonly property real grip: Skin.grip
  readonly property real at: Math.max(0, Math.min(1, progress)) * (width - grip) + grip / 2
  readonly property var tones: (level ? Skin.p.level : Skin.p.fill) || []
  function tone(i) { return tones.length ? tones[Math.min(i, tones.length - 1)] : "transparent" }

  Rectangle {
    id: tube
    width: parent.width
    height: 8 * root.u
    y: Math.round((parent.height - height) / 2 / root.u) * root.u
    radius: height / 2
    color: Skin.p.track || "transparent"
    border.width: root.u
    border.color: Skin.p.trackLine || "transparent"
    Rectangle {
      x: 2 * root.u
      y: x
      width: Math.max(height, root.at - x)
      height: parent.height - 2 * y
      radius: height / 2
      gradient: Gradient {
        GradientStop { position: 0; color: root.tone(1) }
        GradientStop { position: 1; color: root.tone(3) }
      }
    }
  }
  Repeater {
    model: root.level ? 4 : 0
    Rectangle {
      id: lamp
      required property int index
      readonly property bool lit: root.progress > index / 4 + 0.005
      x: (-25 + index * 5.5) * root.u
      y: tube.y + tube.height / 2 + 5 * root.u - height
      width: 4 * root.u
      height: (4 + index * 2) * root.u
      radius: 1.2 * root.u
      color: lit ? root.tone(2) : Skin.p.track || "transparent"
      border.width: root.u
      border.color: lit ? root.tone(4) : Skin.p.trackLine || "transparent"
    }
  }
  Image {
    source: Skin.art(root.level && Skin.p.levelKnob || Skin.p.knob)
    width: 22 * root.u
    height: width
    x: root.at - width / 2
    y: tube.y + (tube.height - height) / 2
  }
}
