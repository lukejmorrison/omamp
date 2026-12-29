import QtQuick
import Quickshell
import "plugin/skin"

// Only a skin that asks for it (`moveset.feel`) gets controls that spring. For any
// other the same button keeps its size and gains nothing. Calm keeps the light and
// drops the spring. A mechanical key has faces of its own and never springs.
ShellRoot {
  id: root
  readonly property bool wanted: Quickshell.env("SKIN_FEEL") === "yes"
  readonly property bool mechanical: Quickshell.env("SKIN_FEEL") === "mechanical"
  Item {
    width: 300; height: 60
    Button { id: button; width: 100; height: 26; text: "Play"; skinKind: "key" }
    Spring { id: spring }
  }
  function count(item, name) {
    var n = String(item).indexOf(name + "_") === 0 ? 1 : 0
    for (var i = 0; item.children && i < item.children.length; i++) n += count(item.children[i], name)
    return n
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_FEEL_FAIL", why); Qt.exit(1) } }
  function faces(item) {
    var n = item.art !== undefined && String(item.art).indexOf(Skin.mode + "-key") === 0 ? 1 : 0
    for (var i = 0; item.children && i < item.children.length; i++) n += faces(item.children[i])
    return n
  }
  function near(a, b) { return Math.abs(a - b) < 0.001 }
  property int step: 0
  property real top: 0
  Timer { interval: 8; running: true; repeat: true; onTriggered: root.top = Math.max(root.top, spring.pop) }
  Timer {
    interval: 600
    running: true
    repeat: true
    onTriggered: {
      if (root.step === 0) {
        root.check(Skin.on && Skin.springy === root.wanted && Skin.springs === root.wanted, "springy is " + Skin.springy)
        root.check(Skin.mechanical === root.mechanical, "mechanical is " + Skin.mechanical)
        root.check(root.faces(button) === (root.mechanical ? 2 : 1), "faces in a key: " + root.faces(button))
        root.check(root.count(button, "Spring") === (root.wanted ? 1 : 0), "springs in a button")
        root.check(button.skinPop === 1 && button.scale === 1, "a button at rest is not its own size")
        spring.over = true
      } else if (root.step === 1) {
        root.check(root.near(spring.pop, root.wanted ? 1.04 : 1), "pointed at: " + spring.pop)
        root.check(spring.light > 0.5, "no light")
        spring.down = true
      } else if (root.step === 2) {
        root.check(root.near(spring.pop, root.wanted ? 0.94 : 1), "pressed: " + spring.pop)
        root.top = 0
        spring.down = false
      } else if (root.step === 3) {
        root.check(root.near(spring.pop, root.wanted ? 1.04 : 1), "let go: " + spring.pop)
        root.check(!root.wanted || root.top > 1.055, "no overshoot: " + root.top)
        // A tap as the pointer leaves, then Calm in the middle of the spring.
        spring.down = true; spring.down = false; spring.over = false
      } else if (root.step === 4) {
        root.check(root.near(spring.pop, 1) && root.near(spring.light, 0), "left behind: " + spring.pop + " " + spring.light)
        spring.over = true; spring.down = true; spring.down = false
        Skin.setCalm(true)
        root.check(spring.pop === 1 && spring.light === 1, "Calm: " + spring.pop + " " + spring.light)
        root.top = 0
      } else {
        root.check(spring.pop === 1 && spring.light === 1 && root.top <= 1, "something moved under Calm")
        console.log("SKIN_FEEL_PASS")
        Qt.quit()
      }
      root.step++
    }
  }
}
