import QtQuick
import Quickshell
import "plugin" as Plugin
import "plugin/skin"

// The windows of a .wsz skin: loose, tiled, rolled up, closed, and handed back to the
// ordinary window when another skin comes. Exactly one of the two surfaces is up at a time.
ShellRoot {
  id: root
  QtObject {
    id: host
    function serviceFor() { return service }
    function hide() { panel.close() }
    property var barConfig: ({layout: {centerEnd: [{id: "quickshell.spotify"}]}})
  }
  Plugin.Service { id: service; shell: host; manifest: ({id: "quickshell.spotify"}) }
  Plugin.Panel { id: panel; shell: host; service: service; manifest: ({id: "quickshell.spotify"}) }
  property int step: 0
  property var steps: [
    [function() { panel.currentTab = "library" }, true, true],
    [function() { Skin.setWinamp({ winampMode: "tiled" }) }, true, false],
    [function() { Skin.setWinamp({ winampMode: "floating", winampShadeMain: true, winampShadeArt: true, winampShadePl: true }) }, true, true],
    [function() { Skin.selectSkin("wsz-red-1-20") }, true, true],
    [function() { Skin.setWinamp({ winampShowArt: false, winampShowPl: false, winampShadeMain: false }) }, true, true],
    [function() { Skin.selectSkin("one") }, false, false],
    [function() { Skin.selectSkin("omamp-classic") }, true, true],
    [function() { Skin.setWinamp({ winampShowArt: true, winampShowPl: true, winampScale: "double" }) }, true, true],
    [function() { Skin.selectSkin("none") }, false, false],
    [function() { Skin.selectSkin("wsz-slip"); Skin.setWinamp({ winampMode: "tiled" }) }, true, false],
    [function() { panel.currentTab = "login" }, false, false]
  ]
  function check(ok, why) { if (!ok) { console.error("WINAMP_MODES_FAIL", why); Qt.exit(1) } }
  Timer {
    interval: 450
    running: true
    repeat: true
    onTriggered: {
      if (!root.step) { service.auth.loggedIn = true; service.auth.sessionChecked = true; service.currentUserId = "me"; panel.open("{}") }
      else {
        var at = root.steps[root.step - 1]
        root.check(panel.opened, "still open after step " + root.step)
        root.check(panel.winampOn === at[1] && panel.winampFloating === at[2], "step " + root.step + ": " + panel.winampOn + " " + panel.winampFloating)
      }
      if (root.step === root.steps.length) { panel.close(); console.log("WINAMP_MODES_PASS"); Qt.quit(); return }
      root.steps[root.step++][0]()
    }
  }
}
