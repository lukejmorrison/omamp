import QtQuick
import Quickshell
import Quickshell.Io
import "plugin/skin"

// A skin that carries its own look: on under every desktop theme, with a day and
// night switch that is remembered. SKIN_STEP=again checks the next start.
ShellRoot {
  id: root
  readonly property bool again: Quickshell.env("SKIN_STEP") === "again"
  property int step: 0
  property var seen: []
  Button { id: button; text: "Play"; iconText: "x" }
  // Calm set before the saved choices are read must not leave the skin off.
  Component.onCompleted: if (Quickshell.env("SKIN_STEP") === "early") Skin.setCalm(true)
  FileView {
    id: theme
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    blockWrites: true
  }
  Connections {
    target: Skin
    function onModeChanged() { root.seen.push(Skin.mode) }
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_OWN_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 600
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (Quickshell.env("SKIN_STEP") === "early") {
        root.check(Skin.on && Skin.calm, "an early change left the skin off")
        console.log("SKIN_OWN_PASS")
        Qt.quit()
      } else if (root.again) {
        root.check(Skin.mode === "b", "the picked look was forgotten: " + Skin.mode)
        root.check(root.seen.indexOf("a") < 0, "the other look flashed at the start")
        root.check(Skin.calm, "Calm was forgotten")
        console.log("SKIN_OWN_PASS")
        Qt.quit()
      } else if (root.step === 1) {
        root.check(Skin.on && Skin.mode === "a", "not on under a theme it does not name")
        root.check(Skin.independent && Skin.canToggleMode, "no switch")
        Skin.toggleMode()
      } else if (root.step === 2) {
        root.check(Skin.mode === "b", "the switch did nothing")
        theme.setText("something-else\n")
      } else if (root.step === 3) {
        root.check(Skin.mode === "b", "a desktop theme changed the look")
        for (var i = 0; i < 41; i++) Skin.toggleMode()
      } else if (root.step === 4) {
        root.check(Skin.mode === "a", "many quick presses ended on the wrong look")
        Skin.toggleMode()
        Skin.setCalm(true)
      } else {
        root.check(Skin.mode === "b" && Skin.calm, "Calm changed the look")
        console.log("SKIN_OWN_PASS")
        Qt.quit()
      }
    }
  }
}
