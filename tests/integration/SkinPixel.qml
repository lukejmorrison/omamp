import QtQuick
import Quickshell
import "plugin/skin"
import "plugin" as Plugin

// A player made of whole key pictures, with a skin that asks for them and with one that does not.
ShellRoot {
  id: root
  readonly property bool wanted: Quickshell.env("SKIN_PIXEL") === "yes"
  Item {
    width: 600
    height: 300
    Plugin.TransportButton { id: previous; skinKind: "cap"; glyphText: "󰒮" }
    Plugin.TransportButton { id: play; y: 40; skinKind: "go"; glyphText: "󰐊" }
    Plugin.TransportButton { id: shuffle; y: 80; glyphText: "󰒟"; selected: true }
    Plugin.TransportButton { id: next; y: 120; skinKind: "cap"; glyphText: "󰒭"; enabled: false }
    Button { id: open; y: 160; text: "Open" }
    Plugin.PlaybackSlider { id: seek; y: 200; width: 300; height: 22; minimum: 0; maximum: 1; sourceValue: 0.5 }
    Plugin.PlaybackSlider { id: tight; y: 240; width: 40; height: 22; minimum: 0; maximum: 1; sourceValue: 0.5 }
    GaugeSprite { id: gauge; y: 270; width: 300; height: 22; level: true; progress: 0.5 }
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_PIXEL_FAIL", why); Qt.exit(1) } }
  // The pictures a key shows, by file name, and whether any of them is smoothed.
  function pictures(item) {
    let found = []
    if (item.visible === false) return found
    if (String(item.source || "").includes("a-t-"))
      found.push(String(item.source).replace(/.*\//, "").replace(/\?.*/, "") + (item.smooth ? " smoothed" : ""))
    for (const child of item.children || []) found = found.concat(pictures(child))
    return found
  }
  Timer {
    interval: 600
    running: true
    onTriggered: {
      root.check(Skin.on, "the skin is not on")
      root.check(Skin.crisp === root.wanted, "whole pixels")
      root.check(open.skinPictured === false, "a key with a word on it took a picture")
      root.check(previous.skinPictured === root.wanted, "previous has its picture")
      if (root.wanted) {
        // One picture pixel is a whole number of screen pixels.
        const dot = Skin.artUnit * Skin.dpr
        root.check(dot >= 1 && dot === Math.round(dot), "a picture pixel is " + dot + " screen pixels")
        root.check(previous.width === 23 * Skin.artUnit && previous.height === 18 * Skin.artUnit, "previous is " + previous.width + " by " + previous.height)
        for (const [key, file] of [[previous, "a-t-prev.png"], [play, "a-t-play.png"], [shuffle, "a-t-shuffle-on.png"], [next, "a-t-next.png"]]) {
          const shown = root.pictures(key)
          root.check(shown.length === 1 && shown[0] === file, file + " shows as " + shown.join(", "))
        }
        root.check(next.opacity === 1, "a key that cannot be used fades")
        root.check(seek.knobSize === 29 * Skin.artUnit, "seek handle is " + seek.knobSize)
        root.check(tight.knobSize < tight.width / 2, "the handle fills a short bar, " + tight.knobSize)
        gauge.progress = 9
        root.check(gauge.at + gauge.grip <= gauge.width, "handle past the end")
        gauge.progress = -1
        root.check(gauge.at === 0, "handle before the start")
      } else {
        root.check(root.pictures(play).length === 0, "a key picture nobody asked for")
        root.check(previous.width === 26 * Skin.u && previous.height === 26 * Skin.u, "previous is " + previous.width + " by " + previous.height)
        root.check(next.opacity < 0.5, "a key that cannot be used")
        root.check(tight.knobSize === seek.knobSize, "the usual handle, " + tight.knobSize)
      }
      console.log("SKIN_PIXEL_PASS")
      Qt.quit()
    }
  }
}
