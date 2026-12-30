import QtQuick
import Quickshell
import "plugin/skin"

// The play history and the way in for omamp, each with a player made up here and no window open.
ShellRoot {
  id: root
  QuietService {
    id: fake
    property bool accountConnected: true
    property bool useRemotePlayback: false
    property var activePlayer: null
    property bool playing: false
    property string currentTrackId: ""
    property string currentUri: currentTrackId ? "spotify:track:" + currentTrackId : ""
    property string title: "It's \"" + currentTrackId + "\"; $(x)"
    property string artist: "Band"
    property string album: "LP"
    property real lengthSeconds: 4
    property real positionSeconds: 0
    property real volume: 0.5
    property bool shuffle: false
    property string repeatMode: "off"
    property string playbackDeviceName: "Desk"
    property string currentUserId: "me"
    property string lastError: ""
    property var asked: []
    property var held: null
    function apiAction(method, path, query, body, text, callback) {
      asked.push([method, path, query, body])
      if (path === "/search") { held = callback; return }
      if (path === "/tracks/bad") { lastError = "Not found"; callback(false, { error: { access_token: "SECRET" } }); return }
      callback(true, { id: "x", email: "SECRET", access_token: "SECRET", nested: [{ refreshToken: "SECRET", name: "kept" }] })
    }
    function togglePlayback() { asked.push("toggle") }
    function next() { asked.push("next") }
    function previous() { asked.push("prev") }
    function seekSeconds(value) { asked.push("seek " + value) }
    function setVolume(value) { asked.push("volume " + value) }
    function setShuffle(value) { asked.push("shuffle " + value) }
    function addToQueue(item) { asked.push("queue " + item.uri + " " + item.type) }
    function playItem(item, items, context) { asked.push("play " + item.uri + " " + item.kind) }
    function sendSonosControl() { return false }
    function sonosPlayMode() { return "" }
    function controlQuery(extra) { return extra }
    function remotePlayerAction(method, path, query) { asked.push(method + " " + path + " " + query.state) }
  }
  function check(ok, why) { if (!ok) { console.error("WINAMP_HISTORY_FAIL", why); Qt.exit(1) } }
  function same(a, b, why) { check(JSON.stringify(a) === JSON.stringify(b), why + ": " + JSON.stringify(a)) }
  readonly property var bridge: WinampMusicBridge

  function doors() {
    var open = ["GET /me", "GET /search", "GET /me/playlists", "GET /me/tracks", "GET /me/player", "GET /me/player/queue", "GET /me/player/devices", "GET /playlists/abc123", "GET /playlists/abc123/items", "GET /playlists/abc123/tracks",
      "GET /users/some.one/playlists", "GET /artists/abc/albums", "GET /albums/abc/tracks", "GET /tracks/abc", "POST /me/playlists", "POST /users/me/playlists", "POST /playlists/abc/items", "POST /me/player/queue", "PUT /me/player/play"]
    var shut = ["DELETE /me/tracks", "DELETE /playlists/abc/items", "PUT /playlists/abc/items", "PUT /me/tracks", "PUT /playlists/abc", "PATCH /me", "GET /me/", "GET /me/top/tracks", "GET /me/../users/x", "GET /me/player/../../x", "GET //evil.example/me",
      "GET https://evil.example/me", "GET /me?x=1", "GET /me#x", "GET /playlists/a%2F..%2Fb", "GET /users/%2e%2e/playlists", "GET /tracks/a/b", "GET /tracks/", "GET me", "GET ", "GET /ME", "GET /me\n", "GET /me /x", "POST /me", "constructor /me", "__proto__ /me", "GET /markets", "POST /api/token"]
    fake.asked = []
    open.forEach(function(one) { var at = one.indexOf(" "), id = bridge.start(one.slice(0, at), one.slice(at + 1), "", ""); check(/^j[0-9a-z]+$/.test(id), "open: " + one + " " + id); bridge.poll(id) })
    check(fake.asked.length === open.length, "each asked once")
    fake.held = null
    fake.asked = []
    shut.forEach(function(one) { var at = one.indexOf(" "); check(bridge.start(one.slice(0, at), one.slice(at + 1), "", "").indexOf("error: not allowed") === 0, "shut: " + one) })
    ;["[1]", "3", "{", "{\"a\":{}}", "{\"A-b\":1}"].forEach(function(query) { check(bridge.start("GET", "/me", query, "").indexOf("error: ") === 0, "query " + query) })
    same(fake.asked, [], "nothing was asked of Spotify")
  }
  function answers() {
    bridge.jobs = ({})
    var id = bridge.start("GET", "/me", "", ""), text = bridge.poll(id)
    check(text.indexOf("SECRET") < 0 && JSON.parse(text).data.nested[0].name === "kept", "no keys in an answer: " + text)
    check(JSON.parse(bridge.poll(id)).ok === false, "read once")
    text = bridge.poll(bridge.start("GET", "/tracks/bad", "", ""))
    check(text.indexOf("SECRET") < 0 && JSON.parse(text).error === "Not found", "what went wrong: " + text)
    id = bridge.start("GET", "/search", "{\"q\":\"a\"}", "")
    same(JSON.parse(bridge.poll(id)).done, false, "waits")
    fake.held(true, { ok: 1 })
    same(JSON.parse(bridge.poll(id)).data, { ok: 1 }, "came later")
    for (var i = 0; i < 32; i++) check(bridge.start("GET", "/search", "", "")[0] === "j", "many")
    check(bridge.start("GET", "/search", "", "") === "error: too many requests at once", "not without end")
    for (var one in bridge.jobs) bridge.jobs[one].at -= 61000
    check(bridge.start("GET", "/search", "", "")[0] === "j" && Object.keys(bridge.jobs).length === 1, "forgotten after a minute")
    fake.held(true, null)
    fake.accountConnected = false
    check(bridge.start("GET", "/me", "", "") === "error: Spotify is not connected" && bridge.control("next", "") === "error: Spotify is not connected", "signed out")
    fake.accountConnected = true
  }
  function keys() {
    fake.asked = []
    fake.playing = false
    ;[["play", ""], ["pause", ""], ["toggle", ""], ["next", ""], ["prev", ""], ["seek", "12.5"], ["volume", "40"], ["shuffle", "on"], ["repeat", "track"], ["repeat", "off"], ["queue", "spotify:track:abc"], ["playUri", "spotify:playlist:abc"]].forEach(function(one) { same(bridge.control(one[0], one[1]), "ok", one.join(" ")) })
    same(fake.asked, ["toggle", "toggle", "next", "prev", "seek 12.5", "volume 0.4", "shuffle true", "PUT /me/player/repeat track", "queue spotify:track:abc track", "play spotify:playlist:abc context"], "done")
    ;[["seek", "-1"], ["seek", "x"], ["volume", "101"], ["shuffle", "1"], ["repeat", "x"], ["queue", "spotify:album:abc"], ["playUri", "file:///x"], ["playUri", ""], ["quit", ""], ["constructor", ""]].forEach(function(one) { check(bridge.control(one[0], one[1]).indexOf("error: ") === 0, "refused: " + one) })
    check(fake.asked.length === 10, "nothing more")
    ;[["play", "{}"], ["play", "{\"items\":[]}"], ["play", "[\"spotify:track:abc\"]"], ["burn", "{\"items\":[\"spotify:track:abc\"]}"], ["queue", "{\"items\":[3]}"], ["queue", "x"]].forEach(function(one) { check(bridge.bring(one[0], one[1]).indexOf("error: ") === 0, "not brought: " + one) })
    fake.asked = []
    var job = JSON.parse(bridge.poll(bridge.bring("queue", "{\"items\":[\"spotify:track:abc\"]}")))
    check(job.done && !job.ok && job.error.indexOf("Spotify does not know") === 0, "brought: " + JSON.stringify(job))
    var now = JSON.parse(bridge.status())
    same([now.connected, now.volume, now.device, now.userId, now.trackId], [true, 50, "Desk", "me", ""], "status")
  }

  property int step: 0
  Component.onCompleted: { WinampHistory.service = fake; WinampMusicBridge.service = fake; WinampEngine.service = fake }
  Timer {
    interval: 500
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (Quickshell.env("DBG")) console.log("DBG {", root.step, JSON.stringify(WinampHistory.heard.one), WinampHistory.waiting.length, WinampHistory.failures)
      if (fake.playing) fake.positionSeconds += 0.5
      if (root.step === 1) { root.doors(); root.answers(); root.keys(); fake.currentTrackId = "one"; fake.positionSeconds = 0; fake.playing = true }
      // Four seconds long, so two of them are a play; then thirty songs skipped through.
      else if (root.step === 8) { fake.currentTrackId = "two"; fake.positionSeconds = 0; for (var i = 0; i < 30; i++) fake.currentTrackId = "skip" + i; fake.currentTrackId = "three" }
      else if (root.step === 16) { fake.playing = false; WinampHistory.rate({ uri: "spotify:track:three", name: "It's \"three\"; $(x)", subtitle: "Band" }, 4); root.same(WinampHistory.stars("three"), 4, "shown at once") }
      else if (root.step === 20) WinampHistory.watched = true
      else if (root.step === 23) {
        root.check(WinampHistory.loaded && !WinampHistory.waiting.length, "read: " + JSON.stringify(WinampHistory.waiting))
        root.same(WinampHistory.played.map(function(one) { return one.id }).sort(), ["one", "three"], "played")
        root.same([WinampHistory.plays("one"), WinampHistory.stars("three"), WinampHistory.rated.length, WinampHistory.rated[0].name], [1, 4, 1, "It's \"three\"; $(x)"], "kept")
        // Left while a song plays: told on the way out.
        fake.currentTrackId = "last"
        fake.positionSeconds = 0
        fake.playing = true
      } else if (root.step === 29) { WinampHistory.service = null; WinampMusicBridge.service = null; WinampEngine.service = null; console.log("WINAMP_HISTORY_PASS"); Qt.quit() }
    }
  }
}
