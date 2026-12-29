import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "plugin/skin"

// Turns a small made-up skin on and off under live controls. Everything the
// skin overrides has to come back exactly as the kit had it.
ShellRoot {
  id: root
  property string plain: ""
  property int step: 0
  Item {
    Button { id: button; text: "Play"; iconText: "x" }
    BorderSurface {
      id: surface
      skin: "panel"
      color: "#123456"
      borderSpec: Commons.Border.flat("#abcdef", 3)
    }
    TextField { id: field; skinSearch: true }
  }
  FileView {
    id: theme
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    blockWrites: true
  }
  function state() {
    return JSON.stringify([String(button.foreground), String(button.color), button.implicitWidth,
      button.implicitHeight, button.borderSpec, String(surface.color), surface.borderSpec,
      field.font.family, field.font.pixelSize, String(field.color), field.leftPadding,
      field.implicitHeight, field.background.opacity])
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_SWITCH_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 600
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 1) {
        root.check(!Skin.on, "a skin is on under a theme it does not name")
        root.plain = root.state()
        theme.setText("test-light\n")
      } else if (root.step === 2) {
        root.check(Skin.on && Skin.mode === "a", "the skin did not turn on")
        root.check(root.state() !== root.plain, "the skin changed nothing")
        theme.setText("test-dark\n")
      } else if (root.step === 3) {
        root.check(Skin.mode === "b", "the skin did not change to its dark mode")
        theme.setText("other\n")
      } else {
        root.check(!Skin.on, "the skin stayed on")
        root.check(root.state() === root.plain, "not restored:\n" + root.plain + "\n" + root.state())
        console.log("SKIN_SWITCH_PASS")
        Qt.quit()
      }
    }
  }
}
