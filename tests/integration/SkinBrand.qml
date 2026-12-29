import QtQuick
import Quickshell
import "plugin" as Plugin
import "plugin/skin"

// The words on the brand plate: never cut, always in the middle, whatever the
// window's width was before. The script also fails on any binding loop.
ShellRoot {
  id: root
  QtObject {
    id: host
    function serviceFor(moduleName) { return spotifyService }
    property var barConfig: ({layout: {centerEnd: [{id: "quickshell.spotify", clientId: "invalid"}]}})
  }
  Plugin.Service { id: spotifyService; shell: host; manifest: ({id: "quickshell.spotify"}) }
  Plugin.Panel { id: panel; shell: host; service: spotifyService; manifest: ({id: "quickshell.spotify"}) }
  function check(ok, why) { if (!ok) { console.error("SKIN_BRAND_FAIL", why); Qt.exit(1) } }
  function find(item, name) {
    if (item.objectName === name) return item
    for (var i = 0; item.children && i < item.children.length; i++) {
      var found = find(item.children[i], name)
      if (found) return found
    }
    return null
  }
  property int step: 0
  Timer {
    interval: 350
    running: true
    repeat: true
    onTriggered: {
      if (root.step === 0) {
        spotifyService.auth.loggedIn = true
        spotifyService.auth.sessionChecked = true
        panel.open("{}")
      } else if (root.step === 1) panel.currentTab = "playlists"
      else {
        root.check(Skin.on, "the skin is not on")
        var row = root.find(panel.brandStage, "brand-row"), content = root.find(row, "brand-content"), title = root.find(row, "brand-title")
        root.check(row && content && title, "no brand row")
        root.check(content.width < row.width + 30, "the content kept an old width: " + content.width)
        root.check(!title.truncated && title.text === "Music for Spotify", "the words are cut: " + title.width)
        root.check(Math.abs(content.x + content.width / 2 - row.width / 2) <= 1, "off center by " + (content.x + content.width / 2 - row.width / 2))
        // The sidebar goes narrow and wide again: the plate has to come back the same.
        var parent = row.parent, was = parent.width
        parent.width = 54; parent.width = was + root.step * 3
        if (root.step > 8) { console.log("SKIN_BRAND_PASS"); Qt.quit() }
      }
      root.step++
    }
  }
}
