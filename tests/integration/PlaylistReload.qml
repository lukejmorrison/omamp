import QtQuick
import Quickshell
import "plugin" as Plugin

// After an edit the open playlist is read again. Its rows stay until the new ones are here, never an empty or half
// list in between, and no reload already on its way puts back what an edit just changed.
ShellRoot {
  id: root
  QtObject {
    id: host
    function serviceFor(moduleName) { return service }
    property var barConfig: ({layout: {centerEnd: [{id: "quickshell.spotify", clientId: "invalid"}]}})
  }
  Plugin.Service { id: service; shell: host; manifest: ({id: "quickshell.spotify"}) }
  Plugin.Removals { id: removals; service: service; wait: 30 }
  property var api: null
  property int least: 100000
  property var gone: []
  property string back: ""
  property int step: -1
  function check(ok, why) { if (!ok) { console.error("PLAYLIST_RELOAD_FAIL step", step, why); Qt.exit(1) } }
  function names() { return service.playlistItems.map(function(row) { return row.name }) }
  function findApi(item) {
    for (var i = 0; i < item.data.length; i++)
      if (item.data[i] && item.data[i].refuseReads !== undefined) return item.data[i]
    return null
  }
  function same(why) {
    check(names().join() === api.songs.join(), why + ": " + names().length + " shown, Spotify has " + api.songs.length)
    check(service.playlistItems.every(function(row, i) { return row.playlistPosition === i && row.playlistSnapshot === "s" + api.revision }), why + ": old positions")
  }
  function remove(at) { gone = gone.concat([names()[at]]); removals.add(service.playlistItems[at], service.selectedPlaylist) }
  Connections {
    target: service
    function onPlaylistItemsChanged() {
      if (root.step < 1) return
      root.least = Math.min(root.least, service.playlistItems.length)
      var shown = service.playlistItems.filter(function(row) { return !removals.hides(row) }).map(function(row) { return row.name })
      root.gone.forEach(function(name) { if (shown.indexOf(name) >= 0) root.back = name })
    }
  }
  Timer {
    id: sidebar
    interval: 450
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 0) {
        root.api = root.findApi(service)
        root.check(root.api, "no fake api")
        service.currentUserId = "me"
        var songs = []
        for (var i = 0; i < 170; i++) songs.push("song" + i)
        root.api.songs = songs
        service.openPlaylist({ kind: "context", type: "playlist", id: "mine", uri: "spotify:playlist:mine", name: "Mine", ownerId: "me", total: 170, snapshotId: "s1" }, 170)
      } else if (root.step === 1) {
        root.same("opened")
        root.remove(60)
      } else if (root.step === 2) {
        root.same("one song removed")
        root.check(root.least >= 169, "the list fell to " + root.least)
        root.remove(3); root.remove(80); root.remove(150)
      } else if (root.step === 3) {
        root.same("three removed at once")
        root.check(root.least >= 166, "the list fell to " + root.least)
        root.check(!root.back, root.back + " came back for a moment")
        // An edit while the reload of the one before it is still on its way.
        service.reorderPlaylistItem(0, 5, service.selectedPlaylist, service.playlistItems.length, service.playlistItems)
        between.start()
      } else if (root.step === 4) {
        root.same("a move during a reload")
        root.check(root.least >= 166, "the list fell to " + root.least)
        root.api.refuseReads = true
        root.remove(10)
      } else if (root.step === 5) {
        root.same("the reload failed")
        root.check(service.playlistItems.length === 165 && !service.playlistItemsLoading, "the rows were lost")
        root.api.refuseReads = false
        service.openPlaylist(service.selectedPlaylist, 0)
        root.check(service.playlistItems.length === 0, "another playlist opens on the old rows")
      } else {
        root.check(service.playlistItems.length === 50 && service.playlistItemsNext, "a fresh open reads one page")
        // The same playlist opened as a page, from search say (#602).
        service.selectedPlaylist = null
        root.least = 100000
        service.openDetail({ kind: "context", type: "playlist", id: "mine", uri: "spotify:playlist:mine", name: "Mine", ownerId: "me", total: 165, snapshotId: "s" + root.api.revision }, "", 165)
        root.step = 100
        sidebar.running = false
        page.start()
      }
    }
  }
  function samePage(why) {
    var rows = service.detailItems
    check(rows.map(function(row) { return row.name }).join() === api.songs.join(), why + ": page has " + rows.length + ", Spotify has " + api.songs.length)
    check(rows.every(function(row, i) { return row.playlistPosition === i && row.playlistSnapshot === "s" + api.revision }), why + ": old positions on the page")
    check(!service.detailLoading && !service.detailRefill, why + ": still loading")
  }
  Connections {
    target: service
    function onDetailItemsChanged() { if (root.step > 101) root.least = Math.min(root.least, service.detailItems.length) }
  }
  Timer {
    id: page
    interval: 450
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 101) {
        root.samePage("page opened")
        root.check(service.activeView === "detail", "the page did not open")
        root.gone = [service.detailItems[60].name]
        service.removePlaylistItem(service.detailItems[60], service.detailItem)
        root.step = 102
      } else if (root.step === 103) {
        root.samePage("one song removed from the page")
        root.check(service.detailItems.length === 164 && root.least >= 164, "the page fell to " + root.least)
        service.reorderPlaylistItem(0, 5, service.detailItem, service.detailItems.length, service.detailItems)
        betweenPage.start()
      } else if (root.step === 104) {
        root.samePage("a move during the page's reload")
        root.check(root.least >= 164, "the page fell to " + root.least)
        root.check(service.activeView === "home", "a reload took him back to the page")
        root.api.refuseReads = true
        service.removePlaylistItem(service.detailItems[10], service.detailItem)
      } else if (root.step === 105) {
        root.samePage("the page's reload failed")
        root.check(service.detailItems.length === 163, "the page's rows were lost")
        root.api.refuseReads = false
        service.openDetail(service.detailItem)
        root.check(service.detailItems.length === 0 && service.activeView === "detail", "a page opens on the old rows")
      } else {
        root.check(service.detailItems.length === 50 && service.detailNext, "a fresh page reads 50")
        console.log("PLAYLIST_RELOAD_PASS"); Qt.quit()
      }
    }
  }
  Timer {
    id: betweenPage
    interval: 35
    onTriggered: {
      root.check(service.detailRefill === undefined || service.detailRefill, "no page reload on its way: the test is late")
      service.activeView = "home"
      service.reorderPlaylistItem(7, 1, service.detailItem, service.detailItems.length, service.detailItems)
    }
  }
  Timer {
    id: between
    interval: 35
    onTriggered: {
      root.check(service.playlistRefill === undefined || service.playlistRefill, "no reload on its way: the test is late")
      service.reorderPlaylistItem(7, 1, service.selectedPlaylist, service.playlistItems.length, service.playlistItems)
    }
  }
}
