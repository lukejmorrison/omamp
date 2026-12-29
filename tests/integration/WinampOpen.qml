import QtQuick
import Quickshell
import "plugin" as Plugin
import "plugin/skin"

// Opening the player of a .wsz skin: from the first frame that shows anything, everything is where it stays.
ShellRoot {
  id: root
  readonly property var player: service
  QtObject {
    id: host
    function serviceFor() { return service }
    function hide() { slot.active = false }
    property var barConfig: ({layout: {centerEnd: [{id: "quickshell.spotify"}]}})
  }
  Plugin.Service { id: service; shell: host; manifest: ({id: "quickshell.spotify"}) }
  // The real shell makes the panel when it is asked for and throws it away when it closes.
  Loader {
    id: slot
    active: false
    sourceComponent: Plugin.Panel { shell: host; service: root.player; manifest: ({id: "quickshell.spotify"}) }
    onLoaded: { root.watch(item); item.currentTab = "library"; item.open("{}") }
  }
  function check(ok, why) { if (!ok) { console.error("WINAMP_OPEN_FAIL", why); Qt.exit(1) } }

  // Everything of note in the item tree of a window: what it is, where, and how clear.
  function drawn(item, x, y, clear, out) {
    clear *= item.opacity
    if (!item.visible || clear === 0) return out
    x += item.x
    y += item.y
    if (item.width > 0 && item.height > 0 && /^(WinampLiveDeck|WinampArtModule|WinampBrowserModule|WinampStageModule|WinampEqModule)/.test(String(item)))
      out.push([String(item).split("_")[0].split("(")[0], x, y, item.width, item.height, item.unit, clear])
    for (var i = 0; i < item.children.length; i++) drawn(item.children[i], x, y, clear, out)
    return out
  }
  property var frames: []
  property int painted: 0
  property var hooked: []
  function look(content) {
    painted++
    var now = drawn(content, 0, 0, 1, [])
    if (now.length) frames.push(JSON.stringify([Skin.dpr, now]))
  }
  function hook(content) {
    var window = content.Window.window
    if (!window || hooked.indexOf(window) >= 0) return
    hooked.push(window)
    window.afterAnimating.connect(function() { root.look(content) })
  }
  function watch(panel) { frames = []; painted = 0; hooked = []; finder.panel = panel; finder.start() }
  Timer {
    id: finder
    property var panel: null
    interval: 1
    repeat: true
    onTriggered: if (panel) root.surfaces(panel, 0)
  }
  function surfaces(thing, deep) {
    if (deep > 6 || !thing) return
    var all = thing.data || []
    for (var i = 0; i < all.length; i++) {
      var one = all[i]
      if (!one) continue
      if (one.contentItem && one.backingWindowVisible !== undefined) hook(one.contentItem)
      else if (one.item !== undefined && one.item && one.item.contentItem) hook(one.item.contentItem)
    }
  }
  readonly property var runs: [["floating", "cold"], ["floating", "again"], ["tiled", "again"], ["tiled", "once more"], ["floating", "back"]]
  property int run: 0
  Timer {
    interval: 700
    running: true
    onTriggered: { service.auth.loggedIn = true; service.auth.sessionChecked = true; service.currentUserId = "me"; open.start() }
  }
  Timer { id: open; interval: 150; onTriggered: { Skin.setWinamp({ winampMode: root.runs[root.run][0] }); slot.active = true; settled.start() } }
  Timer {
    id: settled
    interval: 1300
    onTriggered: {
      var name = root.runs[root.run].join(" ")
      finder.stop()
      root.check(root.frames.length > 0, name + ": nothing seen in " + root.painted + " frames of " + root.hooked.length + " windows")
      if (!root.frames.length) return
      var last = root.frames[root.frames.length - 1], other = root.frames.findIndex(function(one) { return one !== last })
      root.check(JSON.parse(last)[1].length === 5, name + ": five windows " + last)
      root.check(other < 0, name + ": frame " + other + " of " + root.frames.length + " is not the last one\n" + root.frames[Math.max(0, other)] + "\n" + last)
      console.log("OPENED", name, "at", JSON.parse(last)[0], root.painted, "frames,", root.frames.length, "with the player")
      slot.active = false
      if (++root.run < root.runs.length) open.start()
      else { console.log("WINAMP_OPEN_PASS"); Qt.quit() }
    }
  }
}
