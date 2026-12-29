import QtQuick
import "."

// A smooth skin's seek and volume bar: a thin round track, a ribbon of color that
// is uncovered as it fills, and a handle. Like Gauge it only draws.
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
    id: track
    width: parent.width
    height: 8 * root.u
    y: Math.round((parent.height - height) / 2 / root.u) * root.u
    radius: height / 2
    color: Skin.p.track || "transparent"
    border.width: root.u
    border.color: Skin.p.trackLine || "transparent"
    Item {
      x: 1.5 * root.u
      y: x
      width: Math.max(0, root.at - x)
      height: parent.height - 2 * y
      clip: true
      Rectangle {
        width: track.width - 3 * root.u
        height: parent.height
        radius: height / 2
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: root.tone(0) }
          GradientStop { position: 0.28; color: root.tone(1) }
          GradientStop { position: 0.55; color: root.tone(2) }
          GradientStop { position: 0.8; color: root.tone(3) }
          GradientStop { position: 1; color: root.tone(4) }
        }
        Rectangle {
          x: 2 * root.u
          y: root.u
          width: parent.width - 2 * x
          height: root.u
          radius: height / 2
          color: "#80ffffff"
        }
      }
    }
  }
  Image {
    visible: root.level
    source: root.level ? Skin.modeArt("hp") : ""
    x: -26 * root.u
    y: Math.round((parent.height - height) / 2 / root.u) * root.u
    width: 28 * root.u
    height: 14 * root.u
  }
  Image {
    source: Skin.art(root.level && Skin.p.levelKnob || Skin.p.knob)
    width: 22 * root.u
    height: width
    x: root.at - width / 2
    y: track.y + (track.height - height) / 2
  }
}
