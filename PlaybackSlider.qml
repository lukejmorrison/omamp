import QtQuick
import qs.Ui
import "skin"

import "Api.js" as Api

// PanelSlider restores liveValue from value immediately after it emits
// released(). Playback controls are asynchronous, so retain the preview that
// moved() established until the backing player acknowledges the command.
PanelSlider {
  id: root

  property real sourceValue: 0
  property bool sourcePending: false
  property real acknowledgeTolerance: 0.01
  property int minimumFeedbackMs: 300
  property int feedbackTimeoutMs: 8000
  property string contextKey: ""
  property bool liveCommit: false
  // The volume bar, which a skin draws as a level.
  property bool level: false
  // Where the bar stands, 0 to 1, with anything the pointer is doing to it.
  readonly property real shownProgress: progress

  property real pendingValue: -1
  property double pendingStartedAt: 0
  property string pendingContextKey: ""
  readonly property bool awaitingFeedback: pendingValue >= minimum

  // These stay outside the loaded face so each one gives the kit's own value
  // back when the skin turns off.
  Binding { target: root; property: "trackColor"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "fillColor"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "knobSize"; value: root.level ? Skin.grip : Skin.gripOn(root.width); when: Skin.on }
  Binding { target: root; property: "knobColor"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "implicitHeight"; value: 22 * Skin.u; when: Skin.on }
  // The kit rings its knob with the bar's color, which would show round a flat, wide handle.
  Binding { target: root; property: "bar"; value: quietBar; when: Skin.on && Skin.smooth && ["deck", "sprite"].indexOf(Skin.pack.gauge) >= 0 }
  QtObject {
    id: quietBar
    readonly property color foreground: "transparent"
    readonly property color background: "transparent"
  }

  Loader {
    anchors.fill: parent
    active: Skin.on
    sourceComponent: Item {
      Loader {
        anchors.fill: parent
        active: Skin.smooth && Skin.pack.gauge === "tube"
        sourceComponent: GaugeTube { progress: root.progress; level: root.level }
      }
      Loader {
        anchors.fill: parent
        active: Skin.smooth && Skin.pack.gauge === "trough"
        sourceComponent: GaugeTrough { progress: root.progress; level: root.level }
      }
      Loader {
        anchors.fill: parent
        active: Skin.smooth && Skin.pack.gauge === "deck"
        sourceComponent: GaugeDeck { progress: root.progress; level: root.level }
      }
      Loader {
        anchors.fill: parent
        active: Skin.crisp && Skin.pack.gauge === "sprite"
        sourceComponent: GaugeSprite { progress: root.progress; level: root.level; held: root.dragging }
      }
      Loader {
        anchors.fill: parent
        active: Skin.smooth && ["tube", "trough", "deck", "sprite"].indexOf(Skin.pack.gauge) < 0
        sourceComponent: GaugeRibbon { progress: root.progress; level: root.level }
      }
      Loader {
        anchors.fill: parent
        active: !Skin.smooth
        sourceComponent: Item {
          Gauge {
            y: Math.round((parent.height / Skin.u - 16) / 2) * Skin.u
            width: parent.width
            progress: root.progress
            level: root.level
          }
        }
      }
    }
  }

  value: awaitingFeedback ? pendingValue : sourceValue

  signal committed(real value, bool live)

  function preview(value) {
    pendingValue = Math.max(minimum, Math.min(maximum, Number(value) || 0))
    if (!pendingContextKey) pendingContextKey = contextKey
  }

  function clearPreview() {
    feedbackTimer.stop()
    pendingValue = -1
    pendingStartedAt = 0
    pendingContextKey = ""
  }

  onMoved: function(value) {
    preview(value)
    // A wheel notch emits moved() and released() with dragging still false, so
    // gating here keeps it at a single commit through the released() path.
    if (liveCommit && dragging) committed(pendingValue, true)
  }
  onReleased: function(value) {
    preview(value)
    pendingStartedAt = Date.now()
    pendingContextKey = contextKey
    feedbackTimer.restart()
    committed(pendingValue, false)
  }
  onContextKeyChanged: {
    if (awaitingFeedback && pendingContextKey
        && contextKey !== pendingContextKey) clearPreview()
  }

  Timer {
    id: feedbackTimer
    interval: 50
    repeat: true
    onTriggered: {
      if (!root.awaitingFeedback) {
        stop()
        return
      }
      if (root.dragging) return
      var elapsed = Date.now() - root.pendingStartedAt
      if (Api.playbackSliderFeedbackComplete(root.sourceValue,
          root.pendingValue, root.sourcePending, elapsed,
          root.acknowledgeTolerance, root.minimumFeedbackMs,
          root.feedbackTimeoutMs))
        root.clearPreview()
    }
  }
}
