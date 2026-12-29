import QtQuick
import Quickshell
import "plugin/skin"

// Skins picked one after another, with plain Omarchy between them. What a surface
// asks for must always belong to the skin whose folder it is looked for in.
ShellRoot {
  id: root
  property int step: 0
  property int looked: 0
  property var picks: ["two", "none", "one", "two", "one", "none", "two"]
  property string asked: Skin.on ? "file://" + Skin.home + "/" + Skin.frame("menu").art : ""
  readonly property color ink: Skin.on ? Skin.p.ink : "#000000"
  onAskedChanged: {
    if (asked === "") return
    looked++
    var parts = asked.split("/")
    check(parts[parts.length - 1] === "only-" + parts[parts.length - 2], "mixed skins: " + asked)
  }
  Button { text: "A" }
  Loader { active: Skin.on; sourceComponent: Frame { width: 40; height: 40; name: "menu" } }
  function check(ok, why) { if (!ok) { console.error("SKIN_SWAP_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 150
    running: true
    repeat: true
    onTriggered: {
      var now = root.step ? root.picks[root.step - 1] : "one"
      root.check(Skin.on === (now !== "none"), now + " is on: " + Skin.on)
      root.check(Skin.canToggleMode === (now !== "none"), "the look switch under " + now)
      if (Skin.on) root.check(Skin.pack.id === now && Skin.mode === "a", "showing " + Skin.pack.id + " for " + now)
      if (root.step < root.picks.length) { Skin.selectSkin(root.picks[root.step++]); return }
      root.check(root.looked >= 6, "only looked " + root.looked + " times")
      console.log("SKIN_SWAP_PASS")
      Qt.quit()
    }
  }
}
