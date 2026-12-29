import QtQuick

// Songs taken out of a playlist wait here for a few seconds. The row leaves
// the list at once, but Spotify hears about it only when the wait is over, so
// Undo cannot fail and nothing is lost if the shell stops in between.
Item {
  id: root
  property var service: null
  property int wait: 6500
  property var waiting: []
  property var sent: null
  property bool sending: false
  readonly property int count: sending ? 0 : waiting.length

  function matches(entry, item) {
    return entry.uri === item.uri && entry.position === item.playlistPosition
  }
  function hides(item) {
    if (!item || !Number.isInteger(item.playlistPosition)) return false
    var id = service && service.selectedPlaylist ? service.selectedPlaylist.id : ""
    if (sent && sent.playlist.id === id && matches(sent, item)
        && item.playlistSnapshot === sent.snapshot) return true
    return waiting.some(function(entry) {
      return entry.playlist.id === id && root.matches(entry, item)
    })
  }
  function add(item, playlist) {
    if (!item || !playlist || !Number.isInteger(item.playlistPosition)) return false
    if (service && service.selectedPlaylist) openId = service.selectedPlaylist.id
    waiting = waiting.concat([{ item: item, playlist: playlist, uri: item.uri,
      position: item.playlistPosition, snapshot: item.playlistSnapshot }])
    if (!sending) timer.restart()
    return true
  }
  // Puts back every song that has not been sent; returns them.
  function undo() {
    timer.stop()
    var back = sending ? [] : waiting
    if (back.length) waiting = []
    return back
  }
  function flush() {
    timer.stop()
    if (!waiting.length) return
    sending = true
    next()
  }
  // The row as the list has it now: a song sent just before gave every row a new snapshot.
  function asShown(entry) {
    var rows = service.selectedPlaylist && service.selectedPlaylist.id === entry.playlist.id
      ? service.playlistItems || [] : []
    var row = rows.find(function(item) { return root.matches(entry, item) })
    return row ? Object.assign({}, entry, { snapshot: row.playlistSnapshot }) : entry
  }
  // Last position first, so the positions still waiting stay right.
  function next() {
    if (!sending || !service || service.playlistActionBusy || stepping) return
    stepping = true
    while (waiting.length && !service.playlistActionBusy) {
      var entry = waiting.reduce(function(a, b) { return b.position > a.position ? b : a })
      sent = asShown(entry)
      waiting = waiting.filter(function(other) { return other !== entry })
      service.removePlaylistItem(entry.item, entry.playlist)
      if (!service.playlistActionBusy && service.lastError !== "") { fail(); break }
    }
    stepping = false
    if (!waiting.length && !service.playlistActionBusy) sending = false
  }
  // Spotify said no: show the songs again. The service already shows why.
  function fail() { sent = null; waiting = []; sending = false }

  property bool stepping: false
  property string openId: ""
  Timer { id: timer; interval: root.wait; onTriggered: root.flush() }
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onPlaylistActionBusyChanged() {
      if (root.service.playlistActionBusy || !root.sending) return
      // lastError is set just after the busy flag drops; look once it has.
      Qt.callLater(function() {
        if (root.sending && root.service.lastError !== "") root.fail()
        else root.next()
      })
    }
    // Another playlist was opened. Every edit gives the open one a new snapshot, which is no reason to send early.
    function onSelectedPlaylistChanged() {
      var id = root.service.selectedPlaylist ? root.service.selectedPlaylist.id : ""
      if (id === root.openId) return
      root.openId = id
      root.flush()
    }
  }
}
