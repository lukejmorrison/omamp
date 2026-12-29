import QtQuick
import Quickshell
import "plugin/skin"
import "plugin" as Plugin

// Sliders on a hi-fi front, with a skin that asks for them and with one that does not.
ShellRoot {
  id: root
  readonly property bool wanted: Quickshell.env("SKIN_DECK") === "yes"
  Item {
    width: 600
    height: 400
    Plugin.PlaybackSlider { id: seek; width: 300; height: 22; minimum: 0; maximum: 1; sourceValue: 0.5 }
    Plugin.PlaybackSlider { id: level; y: 40; width: 300; height: 22; minimum: 0; maximum: 1; sourceValue: 0.5; level: true }
    GaugeDeck { id: gauge; y: 80; width: 300; height: 22; level: true; progress: 0.5 }
    Button { id: more; y: 230; text: "Load more"; skinQuiet: true }
    Button { id: blocked; y: 260; text: "Play"; skinKind: "go"; enabled: false }
    Plugin.TransportButton { id: key; y: 300; skinKind: "cap"; glyphText: "<" }
    ListView { id: songs; y: 120; width: 200; height: 100; model: 50; delegate: Item { width: 200; height: 20 } }
    ScrollThumb { id: thumb; list: songs; y: 120; x: 200; width: 12; height: 100 }
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_DECK_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 600
    running: true
    onTriggered: {
      root.check(Skin.on, "the skin is not on")
      root.check(String(Skin.tone("titleInk", "#abcdef")) === (root.wanted ? "#123456" : "#abcdef"), "a color for one place")
      root.check(seek.knobSize === (root.wanted ? 30 * Skin.u : Skin.grip), "seek handle is " + seek.knobSize)
      root.check(level.knobSize === Skin.grip, "level handle is " + level.knobSize)
      // The bank, the quiet key, the dark face and the ramp are opt-ins too.
      root.check(Skin.sign("chevron", "x") === (root.wanted ? "v" : "x"), "a sign for one place")
      root.check(gauge.ramped === root.wanted, "the ramp")
      root.check(more.skinHushed === root.wanted, "the quiet key")
      root.check(blocked.skinOff === root.wanted && Math.abs(blocked.opacity - (root.wanted ? 1 : 0.45)) < 0.01, "a key that cannot be used, " + blocked.opacity)
      root.check(key.width === (root.wanted ? 28 : 26) * Skin.u && key.height === 26 * Skin.u, "previous is " + key.width + " by " + key.height)
      if (root.wanted) {
        root.check(seek.bar && seek.bar.background.a === 0, "the kit's ring shows")
        root.check(Math.abs(gauge.tone.r - 0.5) < 0.01 && Math.abs(gauge.tone.g - 0.5) < 0.01, "level color " + gauge.tone)
        gauge.progress = 2
        root.check(gauge.tone.r === 1 && gauge.tone.g === 0, "level color past the end")
        root.check(gauge.at <= gauge.width, "handle past the end")
        songs.positionViewAtEnd()
        root.check(thumb.size >= 20 * Skin.u && thumb.way > 0 && thumb.room > 800, "scroll handle")
        songs.model = 1
        root.check(thumb.room === 0, "scroll handle with one song")
      } else root.check(!seek.bar, "the slider's bar changed")
      console.log("SKIN_DECK_PASS")
      Qt.quit()
    }
  }
}
