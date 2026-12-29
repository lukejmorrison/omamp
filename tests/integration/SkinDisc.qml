import QtQuick
import Quickshell
import "plugin/skin"

// Covers on discs are only for a smooth skin that asks (`artShape: "disc"`). The one
// that may turn does so while music plays, and stops where it is for a pause or Calm.
// SKIN_DISC is "disc" when this run should have them.
ShellRoot {
  id: root
  readonly property bool wanted: Quickshell.env("SKIN_DISC") === "disc"
  property bool music: true
  property int step: 0
  property real was: 0
  property bool droppedLoaded: false
  readonly property string redSvg: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='64' height='32'><rect width='64' height='32' fill='red'/></svg>"
  readonly property string blueSvg: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='64' height='32'><rect width='64' height='32' fill='blue'/></svg>"
  Image {
    id: cover
    visible: false
    source: root.redSvg
  }
  Item {
    BorderSurface { id: mat; skin: "art"; width: 40; height: 40 }
    DiscArt {
      id: turning
      width: 40; height: 40
      picture: cover
      spins: true
      playing: root.music
      keepPrevious: true
      onLoadedChanged: if (root.step >= 1 && !loaded) root.droppedLoaded = true
    }
    DiscArt { id: row; width: 40; height: 40; picture: cover; playing: root.music }
    DiscArt { id: empty; width: 40; height: 40; spins: true; playing: true }
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_DISC_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 350
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 1) {
        root.check(Skin.on, "the skin is off")
        root.check(Skin.discs === root.wanted, "discs are " + Skin.discs)
        root.check(mat.square === !root.wanted, "a square cover lost its card, or a disc kept it")
        if (!root.wanted) { console.log("SKIN_DISC_PASS"); Qt.quit(); return }
        root.check(cover.status === Image.Ready && turning.loaded, "no picture")
        root.check(turning.turning && turning.angle > 0, "the player's disc stands still")
        root.check(!row.turning && row.angle === 0, "a disc in a list turns")
        root.check(!empty.turning && !empty.loaded, "a bare disc turns")
        root.music = false
        root.was = turning.angle
      } else if (root.step === 2) {
        root.check(!turning.turning && turning.angle === root.was, "a pause moved the disc")
        root.music = true
      } else if (root.step === 3) {
        root.check(turning.angle > root.was && turning.angle < root.was + 40, "it did not go on from where it was")
        Skin.setCalm(true)
        root.was = turning.angle
      } else if (root.step === 4) {
        root.check(!turning.turning && turning.angle === root.was, "the disc turns under Calm")
        Skin.setCalm(false)
        cover.source = root.blueSvg
      } else {
        root.check(turning.turning, "the disc did not start again after Calm")
        root.check(!root.droppedLoaded, "keepPrevious disc dropped loaded during track swap")
        root.check(String(turning.shownPicture.source) === String(cover.source), "disc did not swap to new cover")
        console.log("SKIN_DISC_PASS")
        Qt.quit()
      }
    }
  }
}
