import QtQuick
import Quickshell
import "plugin/skin"

// Files dropped on the player, one after another: good ones go on at once, bad ones are
// named and change nothing. What the windows look like is kept in the same state file.
ShellRoot {
  id: root
  readonly property string files: Quickshell.env("WSZ_FILES")
  property int step: 0
  property var steps: [
    ["file://" + encodeURI(files + "/Red #1 %20 é.wsz").replace(/#/g, "%23"), "wsz-red-1-20"],
    [files + "/cut.wsz", ""],
    [files + "/words.wsz", ""],
    [files + "/modern.wal", ""],
    [files + "/nomain.wsz", ""],
    [files + "/missing.wsz", ""],
    ["https://example.org/a.wsz", ""],
    [files + "/slip.wsz", "wsz-slip"],
    [files + "/base.wsz", "omamp-classic"]
  ]
  function check(ok, why) { if (!ok) { console.error("SKIN_WSZ_FAIL", why); Qt.exit(1) } }
  Connections {
    target: Skin
    function onWszImportStatus(ok, slug, message) {
      var want = root.steps[root.step][1], had = root.shown
      root.check(ok === (want !== "") && slug === want, root.steps[root.step][0] + ": " + ok + " " + slug + " " + message)
      root.check(message.length > 4, "nothing said about " + root.steps[root.step][0])
      if (!ok) root.check(Skin.activeSkin === had, "a bad file changed the skin")
      Qt.callLater(root.next)
    }
  }
  property string shown: "none"
  function next() {
    shown = Skin.activeSkin
    step++
    if (step < steps.length) Skin.importWsz(steps[step][0])
    else settle.start()
  }
  Timer { interval: 200; running: true; onTriggered: { root.shown = Skin.activeSkin; Skin.importWsz(root.steps[0][0]) } }
  Timer {
    id: settle
    interval: 600
    onTriggered: {
      root.check(Skin.wszDeck && Skin.pack.version >= 9, "the last skin is on")
      var found = Skin.availableSkins.filter(function(skin) { return skin.wszDeck && skin.preview })
      root.check(found.length === 3, "skins in the list: " + found.length)
      // The windows' own settings: usual ones first, odd ones refused, whole ones kept.
      root.check(Skin.winampMode === "floating" && Skin.winampScale === "auto" && Skin.winampShowArt && Skin.winampShowPl, "usual settings")
      Skin.setWinamp({ winampMode: "tiled", winampShadePl: true, nonsense: 4 })
      Skin.loadWinamp({ winampMode: "sideways", winampScale: 7, winampPlaces: { unit: 1, main: ["a", 2] } })
      root.check(Skin.winampMode === "floating" && Skin.winampScale === "auto" && Skin.winampPlaces === null, "odd settings refused")
      Skin.setWinamp({ winampMode: "tiled", winampPlaces: { unit: 1.875, main: [10, 40], art: [10, 257.5], pl: [10, 475, 516, 400] } })
      for (var scale of [1, 1.6, 2]) {
        Skin.dpr = scale
        for (var way of ["auto", "normal", "double"]) {
          Skin.setWinamp({ winampScale: way })
          var pixels = Skin.winampUnit(1600, 1000, false) * scale
          root.check(Math.abs(pixels - Math.round(pixels)) < 0.001 && pixels >= 1, "whole screen pixels at " + scale + " " + way + ": " + pixels)
        }
      }
      Skin.setWinamp({ winampScale: "normal" })
      Skin.selectSkin("none")
      root.check(!Skin.wszDeck, "plain again")
      done.start()
    }
  }
  Timer { id: done; interval: 700; onTriggered: { console.log("SKIN_WSZ_PASS"); Qt.quit() } }
}
