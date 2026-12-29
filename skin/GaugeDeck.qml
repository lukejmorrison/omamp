import QtQuick
import "."

// A smooth skin's sliders on a hi-fi front (`gauge: "deck"`). The seek bar is a groove
// sunk in the metal with a wide handle in it. The level bar is a lit groove: all of it
// takes the color that stands for the level, from the first of `level` to the last.
// With `levelRamp` the groove is dark and the lit part shows every color it has passed.
// Like Gauge it only draws.
Item {
  id: root
  property real progress: 0
  property bool level: false
  readonly property real u: Skin.u
  readonly property real grip: level ? Skin.grip : Skin.seekGrip
  readonly property real part: Math.max(0, Math.min(1, progress))
  readonly property real at: part * Math.max(0, width - grip) + grip / 2
  readonly property real middle: Math.round(height / 2 / u) * u
  readonly property bool ramped: level && Skin.pack.levelRamp === true
  readonly property color tone: ramp(Skin.p.level || [], part)

  function ramp(tones, k) {
    if (!tones.length) return "transparent"
    var spot = k * (tones.length - 1), i = Math.min(Math.floor(spot), tones.length - 2)
    if (i < 0) return tones[0]
    var a = Qt.color(tones[i]), b = Qt.color(tones[i + 1]), f = spot - i
    return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1)
  }

  Rectangle {
    width: parent.width
    height: (root.level ? 8 : 12) * root.u
    y: root.middle - height / 2
    color: Skin.p.trackLine || "transparent"
    // Dark above and to the left, light below and to the right: it lies deeper than the metal.
    Rectangle { width: parent.width - root.u; height: parent.height - root.u; color: Skin.p.trackShade || "transparent" }
    Rectangle {
      x: root.u
      y: root.u
      width: parent.width - 2 * root.u
      height: parent.height - 2 * root.u
      color: Skin.p.track || "transparent"
      gradient: root.level && !root.ramped ? lit : null
      Gradient {
        id: lit
        GradientStop { position: 0; color: Qt.darker(root.tone, 2.1) }
        GradientStop { position: 0.55; color: root.tone }
        GradientStop { position: 1; color: Qt.lighter(root.tone, 1.12) }
      }
      Loader {
        active: root.ramped
        sourceComponent: Item {
          width: Math.max(0, root.at - root.u)
          height: root.height > 0 ? 6 * root.u : 0
          clip: true
          Rectangle {
            width: root.width - 2 * root.u
            height: parent.height
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.08; color: root.ramp(Skin.p.level || [], 0) }
              GradientStop { position: 0.42; color: root.ramp(Skin.p.level || [], 1 / 3) }
              GradientStop { position: 0.7; color: root.ramp(Skin.p.level || [], 2 / 3) }
              GradientStop { position: 0.96; color: root.ramp(Skin.p.level || [], 1) }
            }
            // Round like the real groove: shaded above, lit below.
            Rectangle { width: parent.width; height: root.u; color: "#70000000" }
            Rectangle { width: parent.width; height: root.u; y: root.u; color: "#30000000" }
            Rectangle { width: parent.width; height: root.u; y: parent.height - 2 * root.u; color: "#38ffffff" }
          }
        }
      }
      Rectangle {
        visible: !root.level
        width: Math.max(0, root.at - root.u)
        height: parent.height
        color: Skin.p.fill ? Skin.p.fill[0] : "transparent"
      }
    }
  }
  Image {
    source: Skin.art(root.level && Skin.p.levelKnob || Skin.p.knob)
    smooth: true
    width: implicitWidth * Skin.artUnit
    height: implicitHeight * Skin.artUnit
    x: root.at - width / 2
    y: root.middle - height / 2
  }
}
