import QtQuick

// Stands in for SpotifyApi.qml: one playlist kept in memory, answered 50 at a time after a short wait.
Item {
  id: root
  property var auth: null
  property var nativeSession: null
  property double rateLimitedUntil: 0
  property var songs: []
  property int revision: 1
  property int wait: 20
  property bool refuseReads: false
  property var edits: []
  function cancelAll() {}
  function cancelSearch() {}
  function search() {}
  function request(method, path, query, body, callback) {
    if (method === "GET" && path === "/playlists/mine") {
      later.createObject(root, { interval: wait, job: function() {
        if (refuseReads) callback(500, null, "Spotify is having trouble")
        else callback(200, { type: "playlist", id: "mine", uri: "spotify:playlist:mine", name: "Mine", owner: { id: "me" },
          snapshot_id: "s" + revision, items: { href: "", total: songs.length } }, "")
      } })
      return
    }
    var match = String(path).match(/\/playlists\/mine\/items(?:\?(?:limit=50|offset=(\d+)))?/)
    if (!match) return
    later.createObject(root, { interval: wait, job: function() { root.answer(method, Number(match[1] || 0), body, callback) } })
  }
  function answer(method, offset, body, callback) {
    if (method === "GET") {
      if (refuseReads) { callback(500, null, "Spotify is having trouble"); return }
      var more = offset + 50 < songs.length
      callback(200, { offset: offset, total: songs.length, snapshot_id: "s" + revision,
        next: more ? "https://api.spotify.com/v1/playlists/mine/items?offset=" + (offset + 50) : null,
        items: songs.slice(offset, offset + 50).map(function(name) {
          return { track: { type: "track", id: name, uri: "spotify:track:" + name, name: name, duration_ms: 1000, artists: [] } }
        }) }, "")
      return
    }
    var list = songs.slice()
    if (method === "DELETE") {
      var item = body.items[0]
      if ("spotify:track:" + list[item.positions[0]] !== item.uri) { callback(400, null, "Wrong row " + JSON.stringify(item)); return }
      list.splice(item.positions[0], 1)
    } else {
      var moved = list.splice(body.range_start, 1)[0]
      list.splice(body.insert_before > body.range_start ? body.insert_before - 1 : body.insert_before, 0, moved)
    }
    songs = list
    revision++
    callback(200, { snapshot_id: "s" + revision }, "")
  }
  Component {
    id: later
    Timer { property var job; running: true; onTriggered: { job(); destroy() } }
  }
}
