import QtQuick
import Quickshell
import "plugin/skin"

// One queue of files, YouTube songs and Spotify songs, with the real mpv playing into nothing, a
// YouTube made up on this computer and a Spotify made up here. No window open.
ShellRoot {
  id: root
  readonly property string music: Quickshell.env("MUSIC")
  function track(id) { return { id: id, uri: "spotify:track:" + id, type: "track", name: "Song " + id, subtitle: "Band " + id, durationMs: 5000, imageUrl: "" } }
  QuietService {
    id: fake
    property bool accountConnected: false
    property bool useRemotePlayback: false
    property var remotePlayback: null
    property var activePlayer: null
    property bool hasMedia: currentTrackId !== ""
    property bool playing: false
    property string currentTrackId: ""
    readonly property var currentTrackItem: currentTrackId ? root.track(currentTrackId) : null
    property string currentUri: currentTrackId ? "spotify:track:" + currentTrackId : ""
    property string title: currentTrackId ? "Song " + currentTrackId : ""
    property string artist: ""
    property string album: ""
    property string artUrl: ""
    property real lengthSeconds: 5
    property real positionSeconds: 0
    property real volume: 0.5
    property bool shuffle: false
    property string repeatMode: "off"
    property bool queueLoaded: true
    property var queue: []
    property string lastError: ""
    property string statusMessage: ""
    property int pendingPlaybackSerial: 0
    property var asked: []
    function start(id) { currentTrackId = id; positionSeconds = 0; playing = true }
    function next() { if (queue.length) { var rest = queue.slice(), one = rest.shift(); queue = rest; start(one.id) } else playing = false }
    function playItem(item, items, context) { asked.push([item.id, (items || []).length, context || ""]); var list = items || [], at = list.findIndex(function(one) { return one.uri === item.uri }); queue = list.slice(at + 1); start(item.id) }
    function togglePlayback() { playing = !playing }
    function seekSeconds(value) { positionSeconds = value }
    function addToQueue(item) { asked.push(["queue", item.id]); queue = [item].concat(queue) }
    function loadPlaybackState() { }
    function apiAction(method, path, query, body, text, callback) { var id = path.split("/").pop(); callback(true, { id: id, uri: "spotify:track:" + id, type: "track", name: "Song " + id, artists: [{ name: "Band" }], album: { name: "LP", images: [] }, duration_ms: 5000 }) }
  }
  Timer {
    interval: 100; repeat: true; running: fake.playing
    onTriggered: { fake.positionSeconds += 0.1; if (fake.positionSeconds >= fake.lengthSeconds) fake.next() }
  }

  readonly property var player: WinampEngine.player
  function fail(why) { console.error("WINAMP_SOURCES_FAIL", why); Qt.exit(1) }
  function check(ok, why) { if (!ok) fail(why) }
  function same(a, b, why) { check(JSON.stringify(a) === JSON.stringify(b), why + ": " + JSON.stringify(a)) }
  function near() { player.seekSeconds(Math.max(0, player.lengthSeconds - 0.8)) }
  function on(name) { return function() { return root.player.playing && root.player.title === name && root.player.positionSeconds > 0.15 } }
  property var songs: []
  property var kept: null
  property var got: null
  property string said: ""
  property string id0: ""

  // Each step: what to do, and what must then come true.
  readonly property var steps: [
    // Nobody signed in: files and YouTube play all the same, and Spotify songs say why they do not.
    [function() { WinampEngine.gather([root.music + "/Neon/01 First.flac", "yt:goodsong001"], function(list, wrong) { root.songs = list; root.said = wrong }) }, function() { return root.songs.length === 2 && root.said === "" }],
    [function() { root.check(!WinampEngine.session && WinampEngine.playList(root.songs, 0, ""), "a list from here") }, on("First Light")],
    [function() { root.same([root.player.lengthSeconds, WinampEngine.source, WinampEngine.khz], [6, "local", "44"], "what plays"); root.player.togglePlayback() }, function() { return !root.player.playing }],
    [function() { root.player.togglePlayback(); root.near() }, on("Song 1")],
    [function() { root.same([WinampEngine.source, WinampEngine.at], ["youtube", 1], "went on"); WinampEngine.enqueue([root.track("a")]); WinampEngine.step(false) }, function() { return WinampEngine.over && WinampEngine.note.indexOf("Connect Spotify") === 0 }],
    [function() { WinampEngine.letGo(); root.check(root.player === fake, "back to Spotify's player") }, function() { return !WinampLocalEngine.playing }],

    // Signed in: Spotify, a file, YouTube, two of Spotify, a file. Each ends by itself.
    [function() { fake.accountConnected = true; WinampEngine.gather(["spotify:track:a", root.music + "/Neon/02 Second.mp3", "yt:goodsong002", "spotify:track:b", "spotify:track:c", root.music + "/Neon/03 Third.wav"], function(list, wrong) { root.songs = list; root.said = wrong }) }, function() { return root.songs.length === 6 && root.said === "" }],
    [function() { root.same(root.songs.map(WinampLibrary.sourceOf), ["spotify", "local", "youtube", "spotify", "spotify", "local"], "sources"); fake.asked = []; WinampEngine.playList(root.songs, 0, "") }, on("Song a")],
    [function() { }, on("Second Shift")],
    [function() { root.check(!fake.playing, "Spotify is quiet"); root.near() }, on("Song 2")],
    [function() { root.near() }, on("Song b")],
    [function() { root.same([WinampLocalEngine.playing, WinampEngine.at], [false, 3], "only Spotify") }, on("Song c")],
    [function() { root.same([fake.asked, WinampEngine.at], [[["a", 1, ""], ["b", 2, ""]], 4], "two of Spotify in one go") }, on("Third Rail")],
    [function() { root.player.previous() }, on("Song c")],
    [function() { WinampEngine.jump(5) }, on("Third Rail")],
    [function() { root.near() }, function() { return WinampEngine.over && !root.player.playing && !fake.playing }],
    [function() { WinampEngine.letGo(); root.check(!WinampEngine.playList([root.track("a"), root.track("b")], 0, ""), "a list of Spotify alone is Spotify's") }, function() { return true }],

    // A file queued behind Spotify's own song; taken out, put back; then Spotify goes on where it was.
    [function() { fake.queue = [root.track("n"), root.track("o")]; fake.start("m") }, function() { return fake.positionSeconds > 0.4 }],
    [function() { WinampEngine.enqueue([root.songs[1]]); root.same(WinampEngine.upcoming.map(function(one) { return one.name }), ["Second Shift", "Song n", "Song o"], "queue") }, function() { return fake.playing && WinampEngine.session }],
    [function() { root.kept = WinampEngine.takeOut([1]); root.check(!WinampEngine.session && fake.playing && fake.currentTrackId === "m", "Spotify's alone again") }, function() { return true }],
    [function() { WinampEngine.enqueue([root.songs[1], root.songs[5]]); root.kept = WinampEngine.takeOut([1]); root.same(WinampEngine.upcomingCount, 3, "out"); root.check(WinampEngine.putBack(root.kept), "undo"); root.same(WinampEngine.upcomingCount, 4, "back"); WinampEngine.move(1, 1)
      root.same(WinampEngine.wholeQueue().map(function(one) { return one.name }), ["Song m", "Third Rail", "Second Shift", "Song n", "Song o"], "moved") }, on("Third Rail")],
    [function() { root.check(!fake.playing, "Spotify is quiet"); root.player.next() }, on("Second Shift")],
    [function() { root.near() }, function() { return !WinampEngine.session && fake.playing && fake.currentTrackId === "n" && fake.queue.length === 1 }],

    // The queue kept as a playlist, and played from there.
    [function() { WinampLibrary.ask({ "do": "create", name: "Mixed \"one\"; $(x)", tracks: root.songs.map(WinampEngine.bare), kind: "mixed", url: "" }, function(ok, made, error) { root.got = ok ? made : { error: error } }) }, function() { return root.got !== null }],
    [function() { root.check(!root.got.error, "kept: " + root.got.error); var id = root.got.uri; root.id0 = id; root.got = null; WinampEngine.gather([id], function(list, wrong) { root.said = wrong; root.got = list }) }, function() { return root.got !== null }],
    [function() { root.same(root.said, "", id0); root.same(root.got.map(function(one) { return one.uri }), root.songs.map(function(one) { return one.uri }), "the same songs"); WinampEngine.playList(root.got, 1, "omamp:playlist:1") }, on("Second Shift")],

    // Somebody starts Spotify elsewhere: that is heard, and the song from here stops.
    [function() { WinampEngine.hushed = 0; fake.start("z") }, function() { return !WinampEngine.session && !WinampLocalEngine.playing && fake.playing }],
    // Songs that are all gone do not go round for ever.
    [function() { fake.playing = false; WinampEngine.playList(["x", "y", "z"].map(function(one) { return { uri: "file:///nowhere/" + one + ".mp3", name: one, type: "track" } }), 0, ""); WinampEngine.repeatMode = "context" }, function() { return WinampEngine.failures === 3 && WinampEngine.over }]
  ]

  property int step: -1
  property double since: 0
  property int both: 0
  Component.onCompleted: { WinampLibrary.watched = true; WinampLibrary.refresh(); WinampEngine.service = fake; go() }
  function go() {
    step++
    if (step >= steps.length) { WinampEngine.letGo(); WinampEngine.service = null; console.log("WINAMP_SOURCES_PASS"); Qt.quit(); return }
    since = Date.now()
    steps[step][0]()
  }
  Timer {
    interval: 40; repeat: true; running: true
    onTriggered: {
      if (fake.playing && WinampLocalEngine.playing) { if (++root.both > 2) root.fail("two at once in step " + root.step) } else root.both = 0
      if (root.steps[root.step][1]()) root.go()
      else if (Date.now() - root.since > 9000) root.fail("step " + root.step + ": " + JSON.stringify([root.player ? root.player.title : "", root.player ? root.player.playing : "", root.player ? root.player.positionSeconds : "", WinampEngine.at, WinampEngine.note, WinampEngine.session, root.songs.length, root.said, root.got]))
    }
  }
}
