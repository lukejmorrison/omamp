import QtQuick
import "."

// How a springy skin's control answers the pointer: it swells and lights up under
// it, is squashed by a press and springs back. It only works out two numbers,
// `pop` (a scale) and `light` (0 to 1); whoever owns it draws them. Under Calm the
// control keeps its size and the light just switches on and off.
Item {
  id: root
  property bool over: false
  property bool down: false
  // The size under the pointer, squashed, and at the top of the spring.
  property real lift: 1.04
  property real squash: 0.94
  property real leap: 0.03
  property real pop: 1
  property real light: 0
  function rest() { return over ? lift : 1 }
  visible: false

  function still() {
    press.stop(); spring.stop(); swell.stop(); breathe.stop()
    pop = 1
    light = over ? 1 : 0
  }
  function answer() {
    if (!Skin.springs) return still()
    breathe.stop()
    if (over) breathe.start()
    else fade.restart()
    // `over` has only just changed: bindings that read it may not have yet.
    if (!down && !spring.running) { swell.stop(); swell.to = rest(); swell.start() }
  }
  onOverChanged: { fade.stop(); answer() }
  onDownChanged: {
    if (!Skin.springs) return still()
    swell.stop()
    if (down) { spring.stop(); press.restart() }
    else {
      press.stop()
      // A quick tap still shows the squash.
      dip.duration = pop > squash + 0.02 ? 45 : 0
      leapUp.to = rest() + leap
      settle.to = rest()
      spring.start()
    }
  }
  Connections {
    target: Skin
    function onSpringsChanged() { fade.stop(); root.still(); if (Skin.springs && root.over) root.answer() }
  }

  NumberAnimation { id: swell; target: root; property: "pop"; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 2.6 }
  NumberAnimation { id: press; target: root; property: "pop"; to: root.squash; duration: 70; easing.type: Easing.OutQuad }
  SequentialAnimation {
    id: spring
    NumberAnimation { id: dip; target: root; property: "pop"; to: root.squash }
    NumberAnimation { id: leapUp; target: root; property: "pop"; duration: 110; easing.type: Easing.OutQuad }
    NumberAnimation { id: settle; target: root; property: "pop"; duration: 170; easing.type: Easing.InOutSine }
    // The pointer may have come or gone while it sprang.
    onFinished: if (!root.down && root.pop !== root.rest()) { swell.to = root.rest(); swell.start() }
  }
  NumberAnimation { id: fade; target: root; property: "light"; to: 0; duration: 160 }
  SequentialAnimation {
    id: breathe
    NumberAnimation { target: root; property: "light"; to: 1; duration: 120; easing.type: Easing.OutQuad }
    SequentialAnimation {
      loops: Animation.Infinite
      NumberAnimation { target: root; property: "light"; to: 0.55; duration: 620; easing.type: Easing.InOutSine }
      NumberAnimation { target: root; property: "light"; to: 1; duration: 620; easing.type: Easing.InOutSine }
    }
  }
}
