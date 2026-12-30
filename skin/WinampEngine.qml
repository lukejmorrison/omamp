pragma Singleton
import QtQuick
import Quickshell
import "."
import "../Api.js" as Api

// Who plays: Spotify, or the engine on this computer (files and YouTube songs). A list of Spotify
// songs alone stays Spotify's own. As soon as a song from elsewhere is played or queued there is a
// `session`: a queue kept here that hands each song to whoever can play it and goes on to the next.
// `player` is what windows and the bar read and press, whoever plays. The bar's own part of the
// player holds this, so it goes on with every window shut.
Item {
  id: root
  property var service: null
  // Let go of it before it goes, so nothing here is worked out from half a service.
  property var known: null
  onServiceChanged: {
    if (!service || service === known) return
    var one = known = service
    one.Component.destruction.connect(function() { if (root.service === one) root.service = null })
  }
  property bool session: false
  // { song, by, k, o }: by is "list", "queue" (put in by hand) or "spotify" (what Spotify had next)
  property var entries: []
  property int at: -1
  readonly property var entry: at >= 0 && at < entries.length ? entries[at] : null
  readonly property var current: entry ? entry.song : null
  readonly property string source: current ? WinampLibrary.sourceOf(current) : ""
  readonly property bool onSpotify: session && source === "spotify"
  readonly property bool here: session && !!current && source !== "spotify"
  readonly property var player: session ? face : service
  readonly property bool canSpotify: !!service && service.accountConnected === true
  // The list it plays from, as the lists of the player are called: "omamp:playlist:3", "local"...
  property string from: ""
  property string repeatMode: "off"
  property bool shuffle: false
  property int serial: 0
  // What comes next, for the queue page. Each song knows its place here, so twice the same is two.
  // Songs queued while nothing played wait with the first one ready; that one is still to come too.
  property bool parked: false
  readonly property int first: parked ? at : at + 1
  readonly property int upcomingCount: session ? entries.length - first : 0
  readonly property var upcoming: !session ? [] : entries.slice(first, first + 1000).map(function(one, i) {
    var song = root.placed(one.song, root.first + i)
    song.entryKey = one.k
    song.byHand = one.by === "queue"
    return song
  })
  function placed(song, place) { var out = ({}); for (var name in song) out[name] = song[name]; out.playlistPosition = place; return out }
  function bare(song) { var out = ({}); for (var name in song) if (["playlistPosition", "entryKey", "byHand"].indexOf(name) < 0) out[name] = song[name]; return out }

  readonly property string khz: here && WinampLocalEngine.samplerate > 0 ? String(Math.floor(WinampLocalEngine.samplerate / 1000)) : "44"

  // --- news ---------------------------------------------------------------------
  property string note: ""
  property int noteTick: 0
  function say(text) { note = text; noteEnd.restart() }
  function problem(text) { say(text); noteTick++ }
  Timer { id: noteEnd; interval: 6000; onTriggered: root.note = "" }
  // What is being waited for, for as long as it takes.
  readonly property int askedLeft: linkQueue.length + (asking ? 1 : 0)
  readonly property string busy: asking ? askedLeft > 1 ? "Checking YouTube (" + askedLeft + " left)" : "Checking YouTube link" : slow ? "Loading song" : ""
  property bool slow: false
  readonly property bool fetching: here && !over && WinampLocalEngine.loading
  onFetchingChanged: { slowly.stop(); slow = false; if (fetching) slowly.start() }
  Timer { id: slowly; interval: 400; onTriggered: root.slow = root.fetching }
  // The songs that were queued last, for a moment: the list points at them.
  property var landed: ({})
  signal queuedNow(int key)
  Timer { id: landedEnd; interval: 6000; onTriggered: root.landed = ({}) }
  function land(list) {
    var map = ({})
    list.forEach(function(one) { map[one.k] = true })
    landed = map
    landedEnd.restart()
    queuedNow(list[0].k)
  }

  // --- starting -----------------------------------------------------------------
  // Plays a list from one of its songs. Says no when Spotify can do it alone.
  function playList(songs, index, where) {
    var all = songs.filter(function(song) { return song && song.uri })
    var first = songs[index] || all[0]
    if (!first || all.every(function(song) { return WinampLibrary.sourceOf(song) === "spotify" }) && !/^omamp:/.test(where || "")) return false
    begin(all.map(function(song, i) { return root.make(song, "list", i) }), all.indexOf(first), where)
    go()
    return true
  }
  function make(song, by, order) { return { song: bare(song), by: by, k: ++serial, o: order === undefined ? serial : order } }
  function begin(list, index, where) {
    WinampRepeat.disable()
    if (!session && service) {
      // Shuffle and repeat stay as they were set.
      shuffle = service.shuffle === true
      repeatMode = ["context", "track"].indexOf(service.repeatMode) >= 0 ? service.repeatMode : "off"
    }
    from = where || ""
    tail = null
    flow = []
    given = []
    untidy = false
    cleared = ""
    failures = 0
    over = parked = false
    if (shuffle && list.length > 1) {
      var first = list[index]
      list = [first].concat(mixed(list.filter(function(one) { return one !== first })))
      index = 0
    }
    entries = list
    at = index
    session = true
  }
  function mixed(list) {
    var out = list.slice()
    for (var i = out.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)), one = out[i]; out[i] = out[j]; out[j] = one }
    return out
  }
  // Back to Spotify alone, or to nothing.
  function letGo() {
    if (!session) return
    session = false
    skipLater.stop()
    WinampLocalEngine.stop()
    entries = []
    at = -1
    from = ""
    tail = null
    flow = []
    sleepAfter = ""
    over = parked = false
  }

  // --- one song after the other ---------------------------------------------------
  property bool over: false
  property int failures: 0
  function go(start, paused) {
    if (!current) return
    skipLater.stop()
    over = parked = false
    if (here) {
      hush()
      WinampLocalEngine.load(current.uri, start || 0, paused === true)
      if (!current.imageUrl && source === "local" || !current.name) know()
    } else {
      WinampLocalEngine.stop()
      if (canSpotify) playSpotify()
      else trouble(service ? "Connect Spotify in SET to play this song" : "Spotify is unavailable")
    }
    soon.restart()
  }
  // A list that only kept the address, as the history does: the name and the picture come after.
  function know() {
    var uri = current.uri
    WinampLibrary.ask({ "do": "songs", uris: [uri] }, function(ok, data) {
      if (!ok || !data[uri] || !root.current || root.current.uri !== uri) return
      var list = root.entries.slice()
      list[root.at] = { song: data[uri], by: list[root.at].by, k: list[root.at].k, o: list[root.at].o, hand: list[root.at].hand }
      root.entries = list
    })
  }
  // `auto`: the song came to its end by itself.
  function step(auto) {
    if (auto && sleepAfter === "track") { finish(); return }
    var next = at + 1
    if (next >= entries.length) {
      if (repeatMode !== "context" || auto && sleepAfter === "context" || !entries.length) { if (auto) finish(); return }
      if (shuffle && entries.length > 2) entries = mixed(entries)
      else if (untidy) entries = inOrder(entries)
      untidy = false
      next = 0
    }
    if (handBack(next)) return
    at = next
    go()
  }
  function finish() {
    if (onSpotify && service.playing) service.togglePlayback()
    WinampLocalEngine.stop()
    if (sleepAfter) say("Sleep timer finished")
    sleepAfter = ""
    over = true
  }
  function trouble(text) {
    problem(text)
    failures++
    over = true
    // A list of songs that are all gone does not go round for ever.
    if (failures < Math.min(6, Math.max(1, entries.length)) && (at + 1 < entries.length || repeatMode === "context")) skipLater.restart()
  }
  Timer { id: skipLater; interval: 1300; onTriggered: root.step(false) }
  Connections {
    target: WinampLocalEngine
    function onEnded() {
      if (!root.here) return
      root.failures = 0
      if (root.repeatMode === "track" && root.sleepAfter === "") root.go()
      else root.step(true)
    }
    function onFailed(text) { if (root.here) root.trouble(text) }
    function onPositionChanged() { if (root.failures && WinampLocalEngine.position > 1) root.failures = 0 }
  }
  // The next YouTube song is looked up while this one plays, so it starts at once.
  Timer {
    id: soon
    interval: 2500
    onTriggered: {
      var next = root.session ? root.entries[root.at + 1 < root.entries.length ? root.at + 1 : 0] : null
      if (next && WinampLibrary.sourceOf(next.song) === "youtube") WinampLocalEngine.prepare(next.song.uri)
    }
  }
  onEntriesChanged: if (session) soon.restart()

  // --- Spotify's turn --------------------------------------------------------------
  // The addresses Spotify plays one after the other by itself, the one it plays now among them.
  property var flow: []
  // After a Spotify list that was joined by other songs: where to go back to.
  property var tail: null
  // Songs put in Spotify's own queue from here, not played yet.
  property var given: []
  property bool mine: false
  property bool arrived: false
  property string alias: ""
  property double asked: 0
  property real lastPlace: 0
  property real lastLength: 0
  property bool looked: false
  property double stuck: 0
  function spotifyUri() { var s = service; return !s ? "" : s.currentTrackId ? "spotify:track:" + s.currentTrackId : String(s.currentUri || "") }
  function spotifyPlace() { return WinampHistory.placeOf(service) }
  function playSpotify() {
    var run = [], one = entry
    // Spotify is given the songs that follow too, as far as they are its own: no gap between them.
    for (var i = at; i < entries.length && run.length < 90 && WinampLibrary.sourceOf(entries[i].song) === "spotify"; i++) run.push(bare(entries[i].song))
    if (service.shuffle === true || service.repeatMode === "track" || service.repeatMode === "context") run = run.slice(0, 1)
    flow = run.map(function(song) { return song.uri })
    arrived = false
    alias = ""
    waitFor()
    mine = true
    service.playItem(run[0], run, "")
    mine = false
  }
  function waitFor() { asked = Date.now(); lastPlace = lastLength = 0; looked = false; stuck = 0 }
  function flows() {
    var next = entries[at + 1], place = flow.indexOf(current.uri)
    return !!next && !sleepAfter && place >= 0 && flow[place + 1] === next.song.uri
  }
  Timer { interval: 250; repeat: true; running: root.onSpotify && !root.over; onTriggered: root.look() }
  function look() {
    var s = service, now = Date.now()
    if (!s || !current) return
    var uri = spotifyUri()
    // Spotify may play the same song under another address.
    if (!arrived && uri && uri !== current.uri && now - asked > 700 && String(s.title || "").toLowerCase() === String(current.name || "").toLowerCase()) alias = uri
    if (uri && (uri === current.uri || uri === alias)) {
      var place = spotifyPlace(), length = Number(s.lengthSeconds) || 0, playing = s.playing === true
      if (!arrived && now - asked > 400) arrived = true
      if (!arrived || length < 3) return
      if (playing) failures = 0
      if (place < length - 14) looked = false
      else if (!looked && place > length - 10) { looked = true; s.loadPlaybackState() }
      var done = playing && place >= length - 0.6 || !playing && lastPlace > lastLength - 3 && lastLength > 0 && (place < 1 || place >= length - 0.6)
      lastPlace = Math.max(place, playing ? 0 : lastPlace)
      lastLength = length
      if (!done || now - asked < 2500) { stuck = 0; return }
      if (repeatMode === "track" && !sleepAfter) { waitFor(); s.seekSeconds(0); if (!playing) s.togglePlayback(); return }
      // It goes on by itself; only when it does not, it is helped.
      if (flows()) { if (!stuck) stuck = now; if (now - stuck < 6000) return }
      step(true)
      return
    }
    if (!arrived) {
      if (now - asked > 20000) trouble("Spotify did not start this song")
      return
    }
    if (!uri) return
    var next = entries[at + 1], before = entries[at - 1]
    var ended = lastLength > 0 && lastPlace >= lastLength - 4
    if (next && next.song.uri === uri) { drop(uri); at++; waitFor(); alias = ""; soon.restart(); atHome() }
    else if (before && before.song.uri === uri && !ended) { at--; waitFor() }
    // Its own idea of what comes next, after our song.
    else if (ended) step(true)
    // Somebody picked something else, here or on another device.
    else letGo()
  }
  function drop(uri) { var place = given.indexOf(uri); if (place >= 0) { var list = given.slice(); list.splice(place, 1); given = list } }
  // Only Spotify's own songs left: it takes over again, with all that comes after them.
  function allSpotify(index) {
    return !!tail && index < entries.length && repeatMode !== "context" && entries.slice(index).every(function(one) { return one.by === "spotify" })
  }
  function atHome() { if (onSpotify && allSpotify(at)) letGo() }
  function handBack(index) {
    if (!allSpotify(index) || !canSpotify) return false
    var list = entries.slice(index).map(function(one) { return one.song }), song = list[0], context = tail.context, queued = given.indexOf(song.uri) >= 0 && service.useRemotePlayback
    var wasPlaying = service.playing === true
    letGo()
    if (queued) {
      drop(song.uri)
      service.next()
      if (!wasPlaying) wake.restart()
    } else {
      mine = true
      service.playItem(song, context ? [] : list, context)
      mine = false
    }
    return true
  }
  Timer { id: wake; interval: 1600; onTriggered: if (!root.session && root.service && !root.service.playing) root.service.togglePlayback() }
  // A song from here and a song from Spotify never play together.
  property double hushed: 0
  function hush() {
    wake.stop()
    if (!service || service.playing !== true) return
    hushed = Date.now()
    service.togglePlayback()
    hushAgain.restart()
  }
  Timer {
    id: hushAgain
    interval: 3000
    onTriggered: if (root.here && root.service && root.service.playing === true) root.service.togglePlayback()
  }
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    // Somebody started Spotify: the last one to press play is heard.
    function onPlayingChanged() {
      var s = root.service
      if (s.playing && root.queueHidden && root.clearHidden()) return
      if (root.here && s.playing && WinampLocalEngine.playing && Date.now() - root.hushed > 7000 && (!s.useRemotePlayback || s.remotePlaybackIsLocal)) root.letGo()
    }
    function onPendingPlaybackSerialChanged() { if (!root.mine) root.cleared = ""; if (!root.mine && root.session) root.letGo() }
    function onSleepEndsAtChanged() { root.setSleep() }
  }

  // --- the queue --------------------------------------------------------------------
  // A song or a few play next, after those queued before them. A whole list goes behind everything
  // that was chosen, but before what Spotify goes on with by itself.
  function enqueue(songs, whole) {
    songs = songs.filter(function(song) { return song && song.uri })
    if (!songs.length) return
    var all = whole === true || songs.length > 10, by = all ? "list" : "queue"
    if (!session) {
      if (songs.every(function(song) { return WinampLibrary.sourceOf(song) === "spotify" })) {
        if (!canSpotify) { problem("Connect Spotify in SET to play this song"); return }
        songs.forEach(function(song) { root.given = root.given.concat([song.uri]).slice(-60); root.service.addToQueue(song) })
        return
      }
      if (!join()) {
        // Nothing plays: the first song waits, ready.
        begin(songs.map(function(song) { return root.make(song, by) }), 0, "")
        over = parked = true
        tellPlace(songs, 0)
        land(entries)
        return
      }
    }
    var list = entries.slice(), place = first, fresh = songs.map(function(song) { return root.make(song, by) })
    if (all) {
      place = list.length
      while (place > first && list[place - 1].by === "spotify" && given.indexOf(list[place - 1].song.uri) < 0) place--
      if (shuffle) fresh = mixed(fresh)
    } else while (place < list.length && (list[place].by === "queue" || list[place].by === "spotify" && given.indexOf(list[place].song.uri) >= 0)) place++
    entries = list.slice(0, place).concat(fresh, list.slice(place))
    tellPlace(songs, place)
    land(fresh)
  }
  function tellPlace(songs, place) {
    var at = place - first + 1, what = songs.length === 1 ? songs[0].name : songs.length + " songs"
    say(at === 1 ? "Queued next \u00b7 " + what : songs.length === 1 ? "Added to queue (#" + at + ") \u00b7 " + what : what + " added to queue (#" + at + "-" + (at + songs.length - 1) + ")")
  }
  // Plays these now and keeps the queue behind them.
  function playInFront(songs) {
    var place = first, fresh = songs.map(function(song) { return root.make(song, "queue") })
    entries = entries.slice(0, place).concat(fresh, entries.slice(place))
    failures = 0
    at = place
    go()
  }
  // Takes the queue over from Spotify while it plays on.
  function join() {
    var s = service, now = s && s.accountConnected && s.hasMedia ? s.currentTrackItem : null
    if (!now) return false
    var next = s.queueLoaded ? s.queue.filter(function(song) { return song && song.uri }) : []
    var state = s.useRemotePlayback ? s.remotePlayback : null, context = state ? String(state.contextUri || "") : ""
    var kept = given.filter(function(uri) { return next.some(function(song) { return song.uri === uri }) })
    begin([make(now, "spotify")], 0, context)
    if (shuffle) shuffle = false
    entries = entries.concat(next.map(function(song) { return root.make(song, "spotify") }))
    given = kept
    tail = { context: /^spotify:(album|playlist):|^spotify:user:[^:]+:collection$/.test(context) ? context : "" }
    flow = entries.map(function(one) { return one.song.uri })
    arrived = true
    alias = ""
    waitFor()
    asked = 0
    if (!s.queueLoaded) s.loadQueue(function() {
      if (!root.session || !root.tail || !s.queue.length) return
      var have = root.entries.map(function(one) { return one.song.uri })
      var late = s.queue.filter(function(song) { return song && song.uri && have.indexOf(song.uri) < 0 })
      root.flow = [now.uri].concat(late.map(function(song) { return song.uri }))
      root.entries = root.entries.concat(late.map(function(song) { return root.make(song, "spotify") }))
    }, undefined, true)
    return true
  }
  function jump(place) { if (place >= 0 && place < entries.length) { at = place; failures = 0; go() } }
  // Takes songs that have not played yet out. Returns what to put back.
  function takeOut(places) {
    var old = entries, was = parked, oldTail = tail, oldFlow = flow.slice()
    var removedSpotify = old.some(function(one, i) { return i >= root.first && places.indexOf(i) >= 0 && one.by === "spotify" })
    entries = old.filter(function(one, i) { return i < root.first || places.indexOf(i) < 0 })
    if (removedSpotify) {
      tail = null
      flow = current ? [current.uri] : []
    }
    if (!entries.length) letGo()
    else atHome()
    return { entries: old, parked: was, tail: oldTail, flow: oldFlow }
  }
  function takeOutSpotify(indices) {
    if (!indices || !indices.length || session || !join()) return null
    var old = entries.slice()
    tail = null
    flow = current ? [current.uri] : []
    var places = indices.map(function(i) { return root.first + i })
    entries = old.filter(function(one, i) { return i < root.first || places.indexOf(i) < 0 })
    say(indices.length === 1 ? "Removed from queue" : indices.length + " songs removed from queue")
    return { entries: old, parked: false, fromSpotify: true }
  }
  // How many songs "Clear queue" would take away.
  readonly property int clearable: session ? upcomingCount : canSpotify && !queueHidden ? (service.queue || []).length : 0
  // Spotify's queue cannot be taken over while nothing plays there. It is hidden then, and really
  // left out as soon as Spotify plays on.
  property string cleared: ""
  readonly property bool queueHidden: !session && cleared !== "" && cleared === queueSign()
  function queueSign() { return service && service.queue ? service.queue.map(function(song) { return song ? song.uri : "" }).join() : "" }
  function clearQueue() {
    if (clearable <= 0) return null
    if (!session) {
      if (!join()) {
        cleared = queueSign()
        say("Queue cleared")
        return { hidden: true }
      }
      var spOld = entries.slice()
      tail = null
      flow = current ? [current.uri] : []
      entries = entries.slice(0, at + 1)
      say("Queue cleared")
      return { entries: spOld, parked: false, fromSpotify: true }
    }
    if (parked) {
      var parkedOld = entries.slice()
      letGo()
      say("Queue cleared")
      return { entries: parkedOld, parked: true }
    }
    var old = entries.slice(), oldTail = tail, oldFlow = flow.slice()
    tail = null
    flow = current ? [current.uri] : []
    entries = entries.slice(0, at + 1)
    say("Queue cleared")
    return { entries: old, parked: false, tail: oldTail, flow: oldFlow }
  }
  function clearHidden() {
    cleared = ""
    if (!join()) return false
    tail = null
    flow = [current.uri]
    entries = entries.slice(0, at + 1)
    return true
  }
  function moveSpotify(index, way) {
    if (session || !join()) return
    tail = null
    flow = current ? [current.uri] : []
    move(first + index, way)
  }
  function putBack(kept) {
    if (!kept) return false
    if (kept.hidden) { cleared = ""; return true }
    if (!session && kept.parked) { begin(kept.entries, 0, ""); entries = kept.entries; at = 0; over = parked = true; return true }
    if (!session || !entry) return false
    if (kept.parked && parked) { entries = kept.entries; at = 0; return true }
    // Songs may have played since; the ones still to come return to their places.
    var have = ({}), list = kept.entries, from = list.findIndex(function(one) { return one.k === root.entry.k })
    if (from < 0) return false
    if (kept.fromSpotify && from === 0 && entries.slice(at + 1).every(function(one) { return one.by === "spotify" })) { letGo(); return true }
    list.forEach(function(one) { have[one.k] = 1 })
    if (kept.tail !== undefined) tail = kept.tail
    if (kept.flow !== undefined) flow = kept.flow.slice()
    entries = entries.slice(0, at + 1).concat(list.slice(from + 1), entries.slice(at + 1).filter(function(one) { return !have[one.k] }))
    atHome()
    return true
  }
  function move(place, way) {
    var to = place + way
    if (place < first || to < first || to >= entries.length) return
    var list = entries.slice()
    list.splice(to, 0, list.splice(place, 1)[0])
    entries = list
  }
  // Everything in the queue, the song playing first: what "Save queue as playlist" keeps.
  function wholeQueue() {
    if (session) return entries.slice(Math.max(0, at)).map(function(one) { return one.song })
    var s = service, now = s ? s.currentTrackItem : null, next = s && s.queueLoaded ? s.queue : []
    return (now ? [now] : []).concat(next).filter(function(song) { return song && /^(track|episode)$/.test(song.type) })
  }
  function setShuffle(on) {
    if (shuffle === on) return
    shuffle = on
    if (!session || !entry) return
    // Only what is still to come moves, and all of it stays: a song from the end of a list does not
    // take the songs before it out of the queue.
    var head = entries.slice(0, first), next = entries.slice(first)
    var own = next.filter(function(one) { return one.by !== "spotify" }), theirs = next.filter(function(one) { return one.by === "spotify" })
    if (on) {
      // What Spotify goes on with stays last, unless there is nothing else to mix.
      if (own.length < 2 && theirs.length) { own = next; theirs = []; tail = null; flow = [current.uri] }
      var before = own
      own = mixed(own)
      for (var i = 0; i < 8 && own.length > 1 && own.every(function(one, n) { return one === before[n] }); i++) own = mixed(own)
      own = own.map(function(one) { return one.by === "queue" ? { song: one.song, by: "list", k: one.k, o: one.o, hand: true } : one })
      say(own.length > 1 ? "Shuffle on \u00b7 " + own.length + " songs mixed" : "Shuffle on")
    } else {
      own = inOrder(own.map(function(one) { return one.hand ? { song: one.song, by: "queue", k: one.k, o: one.o } : one }))
      theirs = inOrder(theirs)
      untidy = true
      say("Shuffle off \u00b7 back in order")
    }
    entries = head.concat(own, theirs)
  }
  // The songs already played keep the order they were played in, until the list starts again.
  property bool untidy: false
  // Those put in by hand first, the rest as the list had them.
  function inOrder(list) {
    return list.slice().sort(function(a, b) { return (a.by === "queue" ? 0 : 1) - (b.by === "queue" ? 0 : 1) || a.o - b.o || a.k - b.k })
  }
  function cycleRepeat() {
    repeatMode = repeatMode === "off" ? "context" : repeatMode === "context" ? "track" : "off"
    say(repeatMode === "track" ? "Repeat one \u00b7 this song plays again and again" : repeatMode === "context" ? "Repeat all" : "Repeat off")
  }

  // --- sleep --------------------------------------------------------------------------
  property string sleepAfter: ""
  readonly property bool sleepActive: sleepAfter !== "" || !!service && service.sleepActive === true
  function sleepText() { return sleepAfter === "track" ? "Sleep after this song" : sleepAfter ? "Sleep after this list" : service ? service.sleepStatusText() : "" }
  function setSleep() {
    var left = service && service.sleepMode === "minutes" ? service.sleepEndsAt - Date.now() : 0
    sleepLater.stop()
    if (left > 0) { sleepLater.interval = Math.max(1, left - 50); sleepLater.start() }
  }
  Timer { id: sleepLater; onTriggered: if (root.here && WinampLocalEngine.playing) WinampLocalEngine.pause() }

  // --- what is dropped, chosen or pasted ------------------------------------------------
  // how: "play" from here on, "queue", or a function that takes the songs.
  property bool taking: false
  function take(paths, how) {
    if (!paths.length) return
    taking = true
    say("Reading…")
    WinampLibrary.ask({ "do": "take", paths: paths }, function(ok, data, error) {
      root.taking = false
      if (!ok || !data.tracks.length) { root.problem(ok ? "There is no music in that" : error); return }
      WinampLibrary.revision++
      WinampLibrary.refresh()
      root.receive(data.tracks, how)
      if (data.skipped) root.say(data.tracks.length + (data.tracks.length === 1 ? " song" : " songs") + ", " + data.skipped + " left out")
    }, function(news) { root.say(news.phase === "looking" ? "Looking for music…" : "Reading " + news.done + " of " + news.total + "…") })
  }
  readonly property bool idle: !(session ? (face.playing || face.loading) : service && service.playing === true)
  function receive(songs, how, whole) {
    if (typeof how === "function") how(songs)
    // Songs that wait in the queue are kept.
    else if (how === "idle" && idle && upcomingCount > 0) playInFront(songs)
    else if (how === "play" || how === "idle" && idle) { if (!playList(songs, 0, "")) { playSpotifyList(songs) } }
    else enqueue(songs, whole)
  }
  function playSpotifyList(songs) {
    if (!canSpotify) { problem("Connect Spotify in SET to play this song"); return }
    letGo()
    service.playItem(songs[0], songs, "")
  }
  // Play with nothing chosen yet: the songs on this computer.
  function playAny() {
    WinampLibrary.ask({ "do": "local" }, function(ok, data) {
      if (ok && data.length) root.playList(data, 0, "local")
      else root.problem("Drop songs here to play them")
    })
  }
  // The songs behind addresses of any kind, in their order: files, folders and lists, YouTube links,
  // Spotify songs, a playlist kept here ("omamp:playlist:3") or everything here ("local").
  function gather(items, done) {
    var out = [], wrong = [], i = 0
    function got(songs) { out = out.concat(songs); next() }
    function bad(text) { if (wrong.indexOf(text) < 0) wrong.push(text); next() }
    function next() {
      if (i >= items.length) { done(out, wrong.join(" ")); return }
      var one = String(items[i++]), paths = [one], match
      var answer = function(pick) { return function(ok, data, error) { if (ok) got(pick(data)); else bad(error) } }
      if (one === "local") WinampLibrary.ask({ "do": "local" }, answer(function(data) { return data }))
      else if (/^omamp:playlist:\d+$/.test(one)) WinampLibrary.ask({ "do": "playlist", id: one }, answer(function(data) { return data.tracks.map(root.bare) }))
      else if (WinampLibrary.link(one) || /^yt:[A-Za-z0-9_-]{11}$/.test(one)) {
        if (!WinampLibrary.youtube) bad("YouTube is off in SET.")
        else WinampLibrary.ask({ "do": "yt-look", url: one[2] === ":" ? "https://www.youtube.com/watch?v=" + one.slice(3) : one, quality: WinampLibrary.quality }, answer(function(data) { root.sound(data); return data.kind === "playlist" ? data.tracks : [data.song] }))
      } else if ((match = /^spotify:(track|episode):([A-Za-z0-9]{1,64})$/.exec(one))) {
        if (!root.canSpotify) bad("Spotify is not connected.")
        else root.service.apiAction("GET", "/" + match[1] + "s/" + match[2], null, null, "", function(ok, data) {
          var song = ok ? Api.normalizeTrack(data, 300) : null
          if (song && song.uri) got([song]); else bad("Spotify does not know " + one + ".")
        })
      } else if (one[0] === "/" || one.indexOf("file:///") === 0) {
        while (i < items.length && (String(items[i])[0] === "/" || String(items[i]).indexOf("file:///") === 0)) paths.push(String(items[i++]))
        WinampLibrary.ask({ "do": "take", paths: paths }, answer(function(data) { WinampLibrary.revision++; return data.tracks }))
      } else bad("Not something to play: " + one.slice(0, 80) + ".")
    }
    next()
  }
  // A link: one song goes where `how` says; a playlist asks first, in the playlist window.
  // Multiple links pasted back-to-back wait in order so rapid-fire pastes never drop earlier links.
  property var offer: null
  // Its first song is looked up while the question stands, so PLAY NOW starts at once.
  onOfferChanged: { var one = offer ? offer.song || offer.tracks[0] : null; if (one) { WinampLocalEngine.warm(); WinampLocalEngine.prepare(one.uri) } }
  property var offerQueue: []
  property var linkQueue: []
  property bool asking: false
  property int askSerial: 0
  function takeLink(url, how) {
    if (!WinampLibrary.youtube) { problem("YouTube is off in SET"); return }
    linkQueue = linkQueue.concat([{ url: url, how: how }])
    if (how === "idle" && idle) WinampLocalEngine.warm()
    if (!asking) pumpLink()
  }
  // Looking at a link to one song also told where its sound is.
  function sound(data, quality) { if (data && data.song) WinampLocalEngine.seed(data.song.uri, data.stream, quality || WinampLibrary.quality) }
  function pumpLink() {
    if (asking || !linkQueue.length) return
    var job = linkQueue[0]
    linkQueue = linkQueue.slice(1)
    var turn = ++askSerial
    asking = true
    var quality = WinampLibrary.quality
    WinampLibrary.ask({ "do": "yt-look", url: job.url, quality: quality }, function(ok, data, error) {
      if (turn !== root.askSerial) return
      root.asking = false
      if (!ok) {
        root.problem(error)
      } else if (data.kind === "playlist") {
        data.how = job.how
        if (root.offer) root.offerQueue = root.offerQueue.concat([data])
        else root.offer = data
      } else {
        root.sound(data, quality)
        root.receive([data.song], job.how)
      }
      if (root.linkQueue.length) root.pumpLink()
    })
  }
  function nextOffer() {
    if (offerQueue.length) { offer = offerQueue[0]; offerQueue = offerQueue.slice(1) }
    else offer = null
  }
  // Leaves the links that are still being looked at; a question that is already there stays.
  function stopAsking() { askSerial++; asking = false; linkQueue = []; say("Stopped checking") }
  function forget() { askSerial++; asking = false; linkQueue = []; offer = null; offerQueue = [] }

  // --- likes, whoever has the song ---------------------------------------------------------
  function isLiked(song) {
    if (!song) return false
    return WinampLibrary.sourceOf(song) !== "spotify" ? WinampLibrary.isLiked(song) : !!service && (service.savedUrisRevision, service.isSaved(song))
  }
  function toggleLiked(song) {
    if (!song) return
    if (WinampLibrary.sourceOf(song) !== "spotify") { var on = !WinampLibrary.isLiked(song); WinampLibrary.setLike(bare(song), on); say(on ? "Added to Liked Songs" : "Removed from Liked Songs") }
    else if (canSpotify) service.toggleSaved(song)
    else problem("Connect Spotify in SET to like this song")
  }

  // --- the player as the windows and the bar see it ------------------------------------------
  // The same names as Service.qml has. Spotify's own answers, but for a song from here.
  readonly property QtObject face: QtObject {
    id: face
    readonly property var s: root.service
    readonly property bool own: root.here
    readonly property var song: root.current
    readonly property bool accountConnected: true
    readonly property bool fullyConnected: true
    readonly property bool loginBusy: false
    readonly property string loginProgress: ""
    readonly property bool sessionPending: false
    readonly property var auth: s ? s.auth : null
    readonly property var daemon: s ? s.daemon : null
    readonly property bool hasPlayer: true
    readonly property bool hasMedia: own || !!s && s.hasMedia
    readonly property bool hasLocalPlayer: !own && !!s && s.hasLocalPlayer
    readonly property var activePlayer: own || !s ? null : s.activePlayer
    readonly property bool useRemotePlayback: !own && !!s && s.useRemotePlayback
    readonly property var remotePlayback: own || !s ? null : s.remotePlayback
    readonly property var pendingRemoteSeek: own || !s ? null : s.pendingRemoteSeek
    readonly property bool sonosControlAvailable: false
    readonly property bool playing: own ? WinampLocalEngine.playing && !root.over : !root.over && !!s && s.playing
    // Asked to play, but still silent: nothing dances to it yet.
    readonly property bool loading: own && WinampLocalEngine.loading && !root.over
    readonly property string title: own ? String(song.name || "") : root.onSpotify && root.over || !s ? String(song && song.name || "") : s.title
    readonly property string artist: own ? String(song.subtitle || "") : s ? s.artist : ""
    readonly property string album: own ? String(song.album || "") : s ? s.album : ""
    readonly property string artUrl: own ? String(song.imageUrl || "") : s ? s.artUrl : ""
    readonly property real positionSeconds: own ? root.over ? 0 : WinampLocalEngine.position : s ? s.positionSeconds : 0
    readonly property real lengthSeconds: own ? WinampLocalEngine.duration > 0 && !root.over ? WinampLocalEngine.duration : (Number(song.durationMs) || 0) / 1000 : s ? s.lengthSeconds : 0
    readonly property int bitrateKbps: own ? WinampLocalEngine.bitrate || Number(song.bitrate) || 0 : s ? s.bitrateKbps : 320
    readonly property string currentUri: song ? String(song.uri) : ""
    readonly property string currentTrackId: own ? String(song.uri) : s ? s.currentTrackId : ""
    readonly property var currentTrackItem: own ? song : s ? s.currentTrackItem : null
    readonly property var currentArtists: own || !s ? [] : s.currentArtists
    readonly property bool currentArtistContextAvailable: !own && !!s && s.currentArtistContextAvailable
    readonly property bool currentAlbumContextAvailable: !own && !!s && s.currentAlbumContextAvailable
    readonly property bool currentTrackSaved: own ? WinampLibrary.isLiked(song) : !!s && s.currentTrackSaved
    readonly property bool currentTrackSaveAvailable: own || !!s && s.currentTrackSaveAvailable
    readonly property bool currentTrackSaveChecking: !own && !!s && s.currentTrackSaveChecking
    readonly property bool currentTrackSaveBusy: !own && !!s && s.currentTrackSaveBusy
    readonly property var currentLyricsSong: !own ? s ? s.currentLyricsSong : null : !song.name || !song.subtitle ? null
      : { id: String(song.uri), title: String(song.name), artist: String(song.subtitle), album: String(song.album || ""), duration: lengthSeconds, coverUrl: "", positionSeconds: 0 }
    readonly property bool lyricsAvailable: showLyrics && currentLyricsSong !== null
    readonly property var lastPlayedItem: null
    readonly property bool canResumeLastPlayed: false
    readonly property bool playbackControllable: true
    readonly property bool playbackStartable: true
    readonly property bool volumeSupported: own || !!s && s.volumeSupported
    readonly property real volume: own ? WinampLocalEngine.volume : s ? s.volume : 0
    readonly property bool volumePending: !own && !!s && s.volumePending
    readonly property string volumeDeviceKey: own ? "this computer" : s ? s.volumeDeviceKey : ""
    readonly property string playbackDeviceName: own ? "This computer" : s ? s.playbackDeviceName : ""
    readonly property bool shuffle: root.shuffle
    readonly property string repeatMode: root.repeatMode
    readonly property string lastError: s ? s.lastError : ""
    readonly property string statusMessage: root.note || (s ? s.statusMessage : "")
    readonly property bool lyricsPluginBusy: !!s && s.lyricsPluginBusy
    readonly property bool artworkEnabled: !s || s.artworkEnabled
    readonly property bool showLyrics: !s || s.showLyrics
    readonly property bool showTrackTitle: !s || s.showTrackTitle
    readonly property bool showArtistName: !!s && s.showArtistName
    readonly property bool showPausedTrack: !s || s.showPausedTrack
    readonly property bool scrollBarText: !!s && s.scrollBarText
    readonly property real scrollSpeed: s ? s.scrollSpeed : 1
    readonly property real maxBarTextWidth: s ? s.maxBarTextWidth : 240
    readonly property bool fixedBarWidth: !!s && s.fixedBarWidth
    readonly property bool shortcutHintsEnabled: !s || s.shortcutHintsEnabled
    signal lyricsPluginPromptRequested(string surface, string availability)
    signal lyricsPluginOpened(string surface)
    signal operationFailed(string reason)

    function togglePlayback() {
      if (root.over) { root.failures = 0; root.go() }
      else if (!own) { if (s) s.togglePlayback() }
      else if (WinampLocalEngine.playing) WinampLocalEngine.pause()
      else if (WinampLocalEngine.loaded) { root.hush(); WinampLocalEngine.play() }
      else root.go()
    }
    function next() {
      var was = root.entry
      root.failures = 0
      root.step(false)
      if (root.repeatMode === "track" && root.session && root.current && root.entry !== was) root.say("Repeat one \u00b7 now on " + root.current.name)
    }
    function previous() {
      root.failures = 0
      if (root.over || positionSeconds > 3.5 || root.at <= 0) { if (root.over) root.go(); else seekSeconds(0) }
      else { root.at--; root.go() }
    }
    function seekSeconds(seconds) { if (own) WinampLocalEngine.seek(Math.max(0, Number(seconds) || 0)); else if (s) { root.waitFor(); root.asked = 0; s.seekSeconds(seconds) } }
    property real loud: 0.8
    function setVolume(value, live) {
      if (!own) { if (s) s.setVolume(value, live); return }
      WinampLocalEngine.setVolume(value)
      WinampLibrary.keepVolume(WinampLocalEngine.volume)
    }
    function toggleMute() {
      if (!own) { if (s) s.toggleMute(); return }
      if (volume > 0.001) { loud = volume; setVolume(0) } else setVolume(loud)
    }
    function setShuffle(on) { root.setShuffle(on === true) }
    function cycleRepeat() { root.cycleRepeat() }
    function toggleCurrentTrackSaved() { if (own) root.toggleLiked(song); else if (s) s.toggleCurrentTrackSaved() }
    function currentContext(kind, done) { if (!own && s) s.currentContext(kind, done) }
    function resolveArtist(name, done) { if (s) s.resolveArtist(name, done) }
    function refreshPosition() { if (!own && s) s.refreshPosition() }
    function loadPlaybackState(done, tell) { if (s) s.loadPlaybackState(done, tell) }
    function requestLyrics(surface) { return s ? s.requestLyrics(surface) : "" }
    function cancelLyricsPlugin(surface) { if (s) s.cancelLyricsPlugin(surface) }
    function confirmLyricsPlugin(surface) { if (s) s.confirmLyricsPlugin(surface) }
    function setUiVisible(name, on) { if (s) s.setUiVisible(name, on) }
    function registerPlayerSurface(surface) { if (s) s.registerPlayerSurface(surface) }
    function unregisterPlayerSurface(surface) { if (s) s.unregisterPlayerSurface(surface) }
    function persistSettings(values) { if (s) s.persistSettings(values) }
    function applySettings(values) { if (s) s.applySettings(values) }
    function stopEngine() { if (s) s.stopEngine() }
    function login() { if (s) s.login() }
    function cancelLogin() { if (s) s.cancelLogin() }
  }
  Connections {
    target: root.session ? root.service : null
    ignoreUnknownSignals: true
    function onLyricsPluginPromptRequested(surface, availability) { root.face.lyricsPluginPromptRequested(surface, availability) }
    function onLyricsPluginOpened(surface) { root.face.lyricsPluginOpened(surface) }
    function onOperationFailed(reason) { root.face.operationFailed(reason) }
  }
  // The volume of the last time.
  Connections { target: WinampLibrary; function onLoadedChanged() { if (WinampLibrary.loaded && !root.here) WinampLocalEngine.volume = WinampLibrary.volume } }
}
