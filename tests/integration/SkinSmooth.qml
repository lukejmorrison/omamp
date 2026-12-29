import QtQuick
import Quickshell
import "plugin" as Plugin
import "plugin/skin"

// A skin is drawn in whole pixels unless it asks to be smooth. The same pack is
// read both ways: without the switch every number has to be the pixel one, even
// though the smooth settings are in the file.
ShellRoot {
  id: root
  readonly property bool wanted: Quickshell.env("SKIN_SMOOTH") === "yes"
  Item {
    width: 400; height: 60
    Plugin.PlaybackSlider { id: slider; width: 300; height: 24 }
  }
  function count(item, name) {
    var n = String(item).indexOf(name + "_") === 0 ? 1 : 0
    for (var i = 0; item.children && i < item.children.length; i++) n += count(item.children[i], name)
    return n
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_SMOOTH_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 600
    running: true
    onTriggered: {
      var u = Skin.u, sizes = [Style.font.caption, Style.font.body, Style.font.title, Style.font.displayLarge, Style.font.icon]
      var expected = (root.wanted ? [12, 14, 17, 26, 18] : [16, 16, 16, 32, 16]).map(function(n) { return Math.round(n * u) })
      root.check(Skin.on && Skin.mode === "a", "the skin is not on")
      root.check(Skin.smooth === root.wanted, "smooth is " + Skin.smooth)
      root.check(JSON.stringify(sizes) === JSON.stringify(expected), "text sizes " + sizes + " not " + expected)
      root.check(Skin.artScale === (root.wanted ? 2 : 1), "art scale " + Skin.artScale)
      root.check(Skin.radius === (root.wanted ? 8 * u : 0), "radius " + Skin.radius)
      root.check(Skin.grip === (root.wanted ? 16 : 12) * u, "grip " + Skin.grip)
      root.check(Skin.slice("key", 5) === (root.wanted ? 12 : 5) && Skin.slice("none", 5) === 5, "slices")
      root.check(Skin.has("key") === root.wanted && !Skin.has("none"), "named art")
      root.check(root.count(slider, "GaugeRibbon") === (root.wanted ? 1 : 0), "ribbon gauge")
      root.check(root.count(slider, "Gauge") === (root.wanted ? 0 : 1), "pixel gauge")
      root.check(Skin.night, "a skin that starts at night is not at night")
      Skin.toggleMode()
      root.check(Skin.wantedMode === "b", "the look did not change")
      later.start()
    }
  }
  Timer {
    id: later
    interval: 400
    onTriggered: {
      root.check(Skin.mode === "b" && !Skin.night, "the second look is still night")
      console.log("SKIN_SMOOTH_PASS")
      Qt.quit()
    }
  }
}
