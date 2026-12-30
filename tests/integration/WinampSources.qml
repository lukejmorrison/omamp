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
    property var playlists: []
    property var playlistItems: []
    property var selectedPlaylist: null
    property var savedTracks: []
    property bool savedTracksLoaded: true
    property string savedTracksNext: ""
    property var savedEpisodes: []
    property string savedEpisodesNext: ""
    property string playlistItemsNext: ""
    property string detailNext: ""
    property string artistSongsNext: ""
    property var detailItem: null
    property var detailItems: []
    property var artistSongs: []
    property string currentUserId: "boss"
    property int savedUrisRevision: 0
    property bool savedTracksLoading: false
    property bool savedEpisodesLoading: false
    property bool queueLoading: false
    property bool playlistItemsLoading: false
    property bool artistSongsLoading: false
    property bool detailLoading: false
    property bool playlistsLoading: false
    property bool searchLoading: false
    property string searchQuery: ""
    property string searchResultQuery: ""
    property string searchError: ""
    property var searchLoadedTypes: ({})
    function searchItems() { return [] }
    function playlistEditable(pl) { return !!pl && pl.type === "playlist" && pl.ownerId === currentUserId }
    function playlistOwned(pl) { return playlistEditable(pl) }
    function editablePlaylists() { return playlists.filter(playlistEditable) }
    function isSaved(song) { return !!song && savedTracks.some(function(one) { return one.uri === song.uri }) }
    function toggleSaved(song) { savedTracks = isSaved(song) ? savedTracks.filter(function(one) { return one.uri !== song.uri }) : [song].concat(savedTracks); savedUrisRevision++ }
    function loadQueue() { }
    function loadLibrary() { }
    function loadSidebarPlaylists() { }
    function openPlaylist(pl) { selectedPlaylist = pl }
    property int pages: 0
    function apiAction(method, path, query, body, text, callback) {
      // A playlist of 120 songs in pages of 50; "hidden" is one Spotify does not share.
      if (path.indexOf("/playlists/hidden/") === 0) { callback(false, null); return }
      if (path.indexOf("/playlists/") >= 0) {
        pages++
        var from = Number((/offset=(\d+)/.exec(path) || [0, 0])[1]), items = []
        for (var i = from; i < Math.min(120, from + 50); i++) items.push({ track: { id: "p" + i, uri: "spotify:track:p" + i, type: "track", name: "Song p" + i, artists: [{ name: "Band" }], duration_ms: 5000 } })
        answers.push(function() { callback(true, { items: items, total: 120, next: from + 50 < 120 ? "https://api.spotify.com/v1/playlists/x/items?offset=" + (from + 50) : null }) })
        later.start()
        return
      }
      var id = path.split("/").pop(); callback(true, { id: id, uri: "spotify:track:" + id, type: "track", name: "Song " + id, artists: [{ name: "Band" }], album: { name: "LP", images: [] }, duration_ms: 5000 }) }
    property var answers: []
    property Timer later: Timer { interval: 30; repeat: true; onTriggered: { var one = fake.answers.shift(); if (one) one(); else stop() } }
  }
  QtObject {
    id: fakePanel
    property var service: fake
    property bool opened: true
    property bool winampOn: true
    property bool accountConnected: fake.accountConnected
    property string currentTab: "queue"
    property string searchText: ""
    property string libraryType: "tracks"
    property bool shownPlaying: WinampEngine.player ? WinampEngine.player.playing : false
    property var winampRemovals: null
    property string restoredPlaylistId: ""
    function chooseTab(t) { currentTab = t }
    function togglePlayback() { WinampEngine.player.togglePlayback() }
    function activateMedia() { }
  }
  WinampModel { id: model; panel: fakePanel }
  Item { id: fakeFrom; width: 20; height: 20 }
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
  function tube(from, to) { var out = []; for (var i = from; i <= to; i++) { var n = ("00" + i).slice(-3); out.push({ uri: "yt:goodsong" + n, name: "Song " + i, subtitle: "Band " + i, type: "track", durationMs: 5000 }) } return out }
  function names(list) { return list.map(function(one) { return one.name }) }
  function entryOf(which) { model.barMenu(which, fakeFrom); return model.menu.items().find(function(one) { return one && one.text.indexOf("Clear queue") === 0 }) }
  function choose(songs, name) { var one = model.playlistChoices(songs)().find(function(row) { return row && !row.off && row.text === name }); check(!!one, "a choice called " + name); one.act() }
  // Nothing dances before there is sound.
  property int early: 0
  property bool waited: false
  property var songs: []
  property var kept: null
  property var got: null
  property string said: ""
  property string id0: ""
  property double since0: 0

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
    [function() { fake.playing = false; WinampEngine.playList(["x", "y", "z"].map(function(one) { return { uri: "file:///nowhere/" + one + ".mp3", name: one, type: "track" } }), 0, ""); WinampEngine.repeatMode = "context" }, function() { return WinampEngine.failures === 3 && WinampEngine.over }],

    // Queue remove & clearQueue on a pure Spotify queue + undo, and on a mixed queue + undo.
    [function() {
      WinampEngine.letGo()
      fake.accountConnected = true
      fake.queue = [root.track("q1"), root.track("q2"), root.track("q3")]
      fake.start("q0")
      model.view = "pl"; model.kind = "queue"
      root.check(model.editable, "Spotify queue is editable")
      var qItems = model.songMenu(fake.queue[1], 1)()
      var qLabels = qItems.filter(Boolean).map(function(one) { return one.text })
      root.check(qLabels.indexOf("Remove from queue") >= 0 && qLabels.indexOf("Remove from queue") <= 4, "queue right-click has Remove near top: " + JSON.stringify(qLabels))
      root.check(qLabels.indexOf("Clear queue") >= 0 && qLabels.indexOf("Clear queue") <= 5, "queue right-click has Clear queue: " + JSON.stringify(qLabels))
      root.check(qLabels.indexOf("Add to queue") < 0, "queue menu skips redundant Add to queue")
      model.picked = ({})
      model.barMenu("add", fakeFrom)
      var addLabels = model.menu.items().filter(Boolean).map(function(one) { return one.text })
      root.check(!addLabels.some(function(t) { return t.indexOf("playing now") >= 0 }), "ADD menu dropped confusing playing-now item: " + JSON.stringify(addLabels))
      root.check(!addLabels.some(function(t) { return t.indexOf("to queue") >= 0 }), "ADD menu hides Add picked to queue while in Queue")
      model.openNowPlayingMenu(10, 10)
      var npLabels = model.menu.items().filter(Boolean).map(function(one) { return one.text })
      root.check(npLabels.indexOf("Add to playlist…") === 0, "NOW PLAYING right-click starts with Add to playlist…: " + JSON.stringify(npLabels))
      model.barMenu("rem", fakeFrom)
      var remItems = model.menu.items()
      var clearEntry = remItems.find(function(one) { return one && one.text.indexOf("Clear queue") === 0 })
      root.check(!!clearEntry && !clearEntry.off, "REM menu has enabled Clear queue with 0 picked")
      // Remove single song from Spotify queue -> stays removed; undo -> returns to Spotify.
      model.remove([fake.queue[1]])
      root.same(WinampEngine.upcoming.map(function(one) { return one.name }), ["Song q1", "Song q3"], "removed q2 from Spotify queue")
      model.undo()
      root.check(!WinampEngine.session, "undo restored pure Spotify queue")
      // Clear entire Spotify queue via REM -> 0 upcoming; undo -> back to Spotify.
      model.clearQueue()
      root.same(WinampEngine.upcomingCount, 0, "cleared Spotify queue")
      model.undo()
      root.check(!WinampEngine.session, "undo restored cleared Spotify queue")
      // Editable playlist (mixed & owned Spotify) + Liked Songs right-click menus all show Remove near top.
      var ownedPl = { id: "p1", uri: "spotify:playlist:p1", type: "playlist", name: "Mine", ownerId: "boss" }
      fake.selectedPlaylist = ownedPl
      fake.playlistItems = [root.track("q1")]
      model.kind = "playlist"
      var plLabels = model.songMenu(fake.playlistItems[0], 0)().filter(Boolean).map(function(one) { return one.text })
      root.check(plLabels.indexOf("Remove from playlist") >= 0 && plLabels.indexOf("Remove from playlist") <= 4, "owned Spotify playlist has Remove near top: " + JSON.stringify(plLabels))
      model.mixed = { id: "1", uri: "omamp:playlist:1", name: "My Mix", own: true }
      model.mixedSongs = [WinampEngine.placed(root.track("q1"), 0)]
      model.kind = "mix"
      var mixLabels = model.songMenu(model.mixedSongs[0], 0)().filter(Boolean).map(function(one) { return one.text })
      root.check(mixLabels.indexOf("Remove from playlist") >= 0 && mixLabels.indexOf("Remove from playlist") <= 4, "mixed playlist has Remove near top: " + JSON.stringify(mixLabels))
      fake.savedTracks = [root.track("q1")]
      model.kind = "liked"
      var likedLabels = model.songMenu(fake.savedTracks[0], 0)().filter(Boolean).map(function(one) { return one.text })
      root.check(likedLabels.indexOf("Remove from Liked Songs") >= 0 && likedLabels.indexOf("Remove from Liked Songs") <= 4, "liked songs has Remove near top: " + JSON.stringify(likedLabels))
    }, function() { return true }],

    // Rapid-fire paste of 5 valid YouTube links + 1 unavailable link in the middle while idle:
    // #1 plays, unavailable link reports error without stalling, #2-#5 queue in exact FIFO order.
    [function() {
      WinampEngine.letGo()
      fake.playing = false
      fake.currentTrackId = ""
      model.view = "pl"; model.kind = "queue"
      model.pasteText("https://youtu.be/goodsong001")
      model.pasteText("https://youtu.be/gone0000001")
      model.pasteText("https://youtu.be/goodsong002")
      model.pasteText("https://youtu.be/goodsong003\nhttps://youtu.be/goodsong004")
      model.pasteText("https://youtu.be/goodsong005")
    }, function() {
      return !WinampEngine.asking && WinampEngine.linkQueue.length === 0 && WinampEngine.session && WinampEngine.wholeQueue().length === 5
    }],
    [function() {
      root.same(WinampEngine.wholeQueue().map(function(one) { return one.uri }),
        ["yt:goodsong001", "yt:goodsong002", "yt:goodsong003", "yt:goodsong004", "yt:goodsong005"], "rapid-fire 5 YouTube links in exact FIFO order")
      // Clear the mixed queue and undo it, 10x back-to-back stress.
      for (var n = 0; n < 10; n++) {
        model.clearQueue()
        root.same(WinampEngine.upcomingCount, 0, "cleared mixed queue #" + n)
        model.undo()
        root.same(WinampEngine.upcomingCount, 4, "undid clear mixed queue #" + n)
      }
      root.check(root.waited && !root.early, "the bars wait for the sound: " + root.waited + " " + root.early)
    }, function() { return true }],

    // Repeat one: the song starts again by itself, twice; Next still goes on, and says so.
    [function() { WinampEngine.letGo(); WinampEngine.playList(root.tube(1, 3), 0, ""); WinampEngine.repeatMode = "off"; model.cycleRepeat(); root.same(model.shownRepeatMode, "context", "all"); model.cycleRepeat(); root.same(model.shownRepeatMode, "track", "one") }, on("Song 1")],
    [function() { root.near(); root.said = "" }, function() { if (root.player.positionSeconds > 4) root.said = "end"; return root.said === "end" && root.player.playing && root.player.title === "Song 1" && root.player.positionSeconds > 0.15 && root.player.positionSeconds < 2 }],
    [function() { root.near(); root.said = "" }, function() { if (root.player.positionSeconds > 4) root.said = "end"; return root.said === "end" && root.player.playing && root.player.title === "Song 1" && root.player.positionSeconds > 0.15 && root.player.positionSeconds < 2 }],
    [function() { root.same(WinampEngine.at, 0, "still the first"); model.deck("next"); root.check(WinampEngine.note.indexOf("Repeat one") === 0, "says so: " + WinampEngine.note) }, on("Song 2")],
    [function() { model.cycleRepeat(); root.same(model.shownRepeatMode, "off", "off"); model.cycleRepeat(); WinampEngine.jump(2) }, on("Song 3")],
    [function() { root.near() }, on("Song 1")],

    // Shuffle mixes everything that is to come and loses nothing, however often it is turned.
    [function() {
      WinampEngine.letGo(); fake.playing = false; fake.currentTrackId = ""; WinampEngine.shuffle = false; fake.shuffle = false
      WinampEngine.enqueue(root.tube(1, 50), true)
      root.same([WinampEngine.parked, WinampEngine.upcomingCount], [true, 50], "waits")
      WinampEngine.jump(0)
    }, on("Song 1")],
    [function() {
      var straight = root.names(WinampEngine.upcoming)
      model.toggleShuffle()
      root.check(model.shownShuffle && WinampEngine.shuffle, "the lamp is on")
      root.same(WinampEngine.upcomingCount, 49, "all there")
      root.check(JSON.stringify(root.names(WinampEngine.upcoming)) !== JSON.stringify(straight), "mixed")
      root.same(root.names(WinampEngine.upcoming).sort(), straight.slice().sort(), "the same songs")
      // To a song of the end of the list, then straight again: the others stay.
      var last = WinampEngine.entries.findIndex(function(one) { return one.song.name === "Song 48" })
      WinampEngine.jump(last); var left = WinampEngine.upcomingCount
      model.toggleShuffle()
      root.check(!model.shownShuffle, "the lamp is off")
      root.same(WinampEngine.upcomingCount, left, "nothing lost")
      var order = WinampEngine.upcoming.map(function(one) { return Number(one.name.slice(5)) })
      root.same(order, order.slice().sort(function(a, b) { return a - b }), "in order")
      WinampEngine.enqueue([root.songs[1]])
      for (var n = 0; n < 200; n++) {
        model.toggleShuffle()
        if (n % 9 === 4) root.player.next()
        else if (n % 9 === 7) root.player.previous()
        if (n % 5 === 0) { model.clearQueue(); model.undo() }
        root.same(WinampEngine.entries.length, 51, "turn " + n)
        root.same(Object.keys(WinampEngine.entries.reduce(function(map, one) { map[one.k] = 1; return map }, {})).length, 51, "each once, turn " + n)
      }
      model.undos = []
    }, function() { return root.player.playing }],

    // One song goes next and says where it went; a whole list goes behind; what Spotify adds stays last.
    [function() { WinampEngine.letGo(); fake.queue = [root.track("n"), root.track("o")]; fake.start("m") }, function() { return fake.positionSeconds > 0.2 }],
    [function() {
      WinampEngine.enqueue(root.tube(1, 20), true)
      root.check(WinampEngine.note.indexOf("20 songs queued") < 0 && WinampEngine.note.indexOf("20 songs") >= 0, WinampEngine.note)
      WinampEngine.enqueue(root.tube(31, 31))
      root.same(WinampEngine.note, "Queued next \u00b7 Song 31", "says where")
      WinampEngine.enqueue(root.tube(32, 32))
      root.same(WinampEngine.note, "Added to queue (#2) \u00b7 Song 32", "says where")
      WinampEngine.enqueue(root.tube(41, 52), true)
      var up = WinampEngine.upcoming
      root.same(root.names([up[0], up[1], up[2], up[21], up[22], up[33], up[34], up[35]]), ["Song 31", "Song 32", "Song 1", "Song 20", "Song 41", "Song 52", "Song n", "Song o"], "places")
      root.same([up[1].byHand, up[2].byHand, WinampEngine.landed[up[22].entryKey]], [true, false, true], "marks")
      root.same(WinampEngine.bare(up[0]).entryKey, undefined, "marks are not kept")
      model.toggleShuffle(); root.same(root.names(WinampEngine.upcoming.slice(34)), ["Song n", "Song o"], "Spotify's stay last")
      model.toggleShuffle(); root.same(root.names(WinampEngine.upcoming.slice(0, 3)), ["Song 31", "Song 32", "Song 1"], "by hand first again")
    }, function() { return true }],
    // Pasted while a queue waits: it plays, and the queue is still there.
    [function() { WinampEngine.letGo(); fake.playing = false; fake.currentTrackId = ""; fake.queue = []; WinampEngine.enqueue(root.tube(1, 12), true); model.pasteText("https://youtu.be/goodsong077"); root.check(WinampEngine.busy.indexOf("Checking YouTube") === 0, "says it looks: " + WinampEngine.busy) }, on("Song 77")],
    [function() { root.same(WinampEngine.upcomingCount, 12, "kept"); root.same(WinampEngine.busy, "", "done looking") }, function() { return true }],
    // Links left alone: nothing comes of them.
    [function() { WinampEngine.letGo(); model.pasteText("https://youtu.be/goodsong001\nhttps://youtu.be/goodsong002"); root.same(WinampEngine.askedLeft, 2, "two"); WinampEngine.stopAsking(); root.same(WinampEngine.askedLeft, 0, "none"); root.since0 = Date.now() }, function() { return Date.now() - root.since0 > 900 }],
    [function() { root.check(!WinampEngine.session, "nothing came") }, function() { return true }],

    // "Clear queue" is there whenever something waits: on any page, for Spotify that is stopped, for a queue that waits.
    [function() {
      model.view = "lib"; root.check(root.entryOf("rem").off, "nothing to clear")
      fake.queue = [root.track("q1"), root.track("q2")]; fake.currentTrackId = ""; fake.playing = false
      ;["lib", "find", "pl"].forEach(function(view) { model.view = view; ["mix", "liked", "queue"].forEach(function(kind) { model.kind = kind; var one = root.entryOf("rem"); root.check(!one.off && one.text === "Clear queue (2)", view + " " + kind + ": " + one.text) }) })
      root.entryOf("rem").act()
      root.same([model.songs.length, root.entryOf("rem").off], [0, true], "cleared while Spotify is stopped")
      model.undo(); root.same(model.songs.length, 2, "back")
      root.entryOf("rem").act(); fake.start("q0")
      root.same([WinampEngine.session, WinampEngine.upcomingCount], [true, 0], "really left out when it plays on")
      WinampEngine.letGo(); fake.playing = false; fake.currentTrackId = ""
      WinampEngine.enqueue(root.tube(1, 3)); model.view = "lib"
      root.same(root.entryOf("rem").text, "Clear queue (3)", "waiting"); root.entryOf("rem").act()
      root.same([WinampEngine.session, WinampEngine.clearable], [false, 2], "only Spotify's own left")
      model.undos = []; fake.queue = []
    }, function() { return true }],

    // A YouTube song into a Spotify playlist: a copy with all its songs, made once, however fast it is asked.
    [function() {
      fake.playlists = [{ id: "x", uri: "spotify:playlist:x", type: "playlist", name: "Road", ownerId: "boss" }, { id: "hidden", uri: "spotify:playlist:hidden", type: "playlist", name: "Theirs", ownerId: "you" }]
      var pure = model.playlistChoices([root.track("a")])().filter(Boolean).map(function(one) { return one.text })
      root.check(pure.indexOf("Road") >= 0 && pure.indexOf("Theirs") < 0, "Spotify songs as before: " + JSON.stringify(pure))
      for (var i = 1; i <= 5; i++) root.choose(root.tube(i, i), "Road")
      root.choose(root.tube(9, 9), "Theirs")
      root.check(WinampEngine.note.indexOf("does not share") >= 0, WinampEngine.note)
      root.got = null
    }, function() { return !model.copying["spotify:playlist:x"] && WinampLibrary.playlists.some(function(one) { return one.sourceUrl === "spotify:playlist:x" && one.total === 125 }) }],
    [function() { root.same(fake.pages, 3, "read once"); root.choose([root.track("zz"), root.tube(6, 6)[0]], "Road") }, function() { var all = WinampLibrary.playlists.filter(function(one) { return one.sourceUrl === "spotify:playlist:x" }); return all.length === 1 && all[0].total === 127 && WinampEngine.note === "Added to mixed copy of “Road”" }],
    [function() { root.same(WinampLibrary.playlists.filter(function(one) { return one.sourceUrl === "spotify:playlist:hidden" }).length, 0, "no half copy") }, function() { return true }]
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
      if (WinampEngine.here && WinampLocalEngine.loading && model.playing) { root.waited = true; if (model.sounding) root.early++ }
      if (fake.playing && WinampLocalEngine.playing) { if (++root.both > 2) root.fail("two at once in step " + root.step) } else root.both = 0
      if (root.steps[root.step][1]()) root.go()
      else if (Date.now() - root.since > 9000) root.fail("step " + root.step + ": " + JSON.stringify([root.player ? root.player.title : "", root.player ? root.player.playing : "", root.player ? root.player.positionSeconds : "", WinampEngine.at, WinampEngine.note, WinampEngine.session, root.songs.length, root.said, root.got]))
    }
  }
}
