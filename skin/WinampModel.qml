import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "../Api.js" as Api

// What the windows of a .wsz skin show, whichever way they are laid out: the open view,
// the list in it, what is picked, and every command. One of these serves the floating
// windows and the tiled rack, so changing the layout keeps your place.
Item {
  id: root
  property var panel: null
  readonly property var service: panel ? panel.service : null
  readonly property bool active: !!panel && panel.opened && panel.winampOn
  // Whoever plays: Spotify, or this computer with a file or a YouTube song (WinampEngine).
  readonly property var player: WinampEngine.session ? WinampEngine.face : service
  readonly property bool connected: !!panel && panel.accountConnected === true
  // Signed in while a window is open: what Spotify has comes in where you are.
  onConnectedChanged: if (active && connected) { service.loadSidebarPlaylists(); service.loadLibrary("tracks", false); if (view === "find") searchMore() }
  onServiceChanged: if (service && !WinampEngine.service) WinampEngine.service = service
  Component.onCompleted: if (service && !WinampEngine.service) WinampEngine.service = service

  // "pl" (songs), "lib", "disc", "find", "set"
  property string view: "lib"
  // "albums", "artists", "shows", "artist" in lib; "foryou" in disc
  property string sub: ""
  property var back: ({ view: "lib", sub: "" })
  // Which songs: "playlist", "liked", "queue", "detail", "episodes", or your own: "h-top", "h-recent", "h-rated";
  // on this computer: "local", and "mix" for a playlist kept here.
  property string kind: "liked"
  property string filter: ""
  property bool filtering: false
  property string sort: "default"
  property string opened: ""
  property var picked: ({})
  property bool naming: false
  property var menu: null
  property bool lyricsPrompt: false
  property var tops: ({})
  // What the pointer is on in another window, for the main window's title line.
  property string hint: ""
  WinampToggles { id: toggles; service: root.service }
  // The lyrics and visualizer window filling the screen; back to its place when it closes.
  property bool stageFull: false
  readonly property alias words: singing
  WinampLyrics {
    id: singing
    service: root.player
    playing: root.playing
    // Asked for behind a visualizer too: the keys say what this song has.
    active: root.active && Skin.winampShowStage
    following: Skin.winampStageMode !== "vis"
  }
  Connections {
    target: Skin
    function onWinampShowStageChanged() { root.stageFull = false }
    function onWinampShadeStageChanged() { root.stageFull = false }
  }
  readonly property string actualRepeatMode: toggles.actualRepeatMode
  readonly property bool actualShuffle: toggles.actualShuffle
  readonly property string shownRepeatMode: toggles.shownRepeatMode
  readonly property bool shownShuffle: toggles.shownShuffle
  function cycleRepeat() { toggles.cycleRepeat() }
  function toggleShuffle() { toggles.toggleShuffle() }
  readonly property string place: view === "pl" ? "pl:" + kind + ":" + (item ? item.id : "") : view + ":" + sub
  signal searchWanted()
  signal shown()

  // --- the songs in the list ------------------------------------------------
  readonly property var item: kind === "mix" ? mixed : !service ? null : kind === "playlist" ? service.selectedPlaylist
    : kind === "detail" ? service.detailItem : null
  readonly property bool artist: kind === "detail" && !!item && item.type === "artist"
  readonly property bool own: kind.indexOf("h-") === 0
  Binding { target: WinampHistory; property: "watched"; value: root.active }
  Binding { target: WinampLibrary; property: "watched"; value: root.active }
  readonly property var removals: panel ? panel.winampRemovals : null
  readonly property var songs: {
    if (!service) return []
    if (kind === "local") return localSongs
    if (kind === "mix") return mixedSongs
    // Your likes from elsewhere first, then Spotify's.
    if (kind === "liked") return WinampLibrary.likes.length ? WinampLibrary.likes.concat(service.savedTracks) : service.savedTracks
    if (kind === "queue") return WinampEngine.session ? WinampEngine.upcoming : WinampEngine.queueHidden ? [] : service.queue
    if (own) return kind === "h-top" ? WinampHistory.played : kind === "h-recent" ? WinampHistory.recent : WinampHistory.rated
    if (kind === "episodes") return service.savedEpisodes
    if (kind === "detail") return artist ? service.artistSongs : service.detailItems
    var waiting = removals ? removals.waiting.length + (removals.sent ? 1 : 0) : 0
    return waiting ? service.playlistItems.filter(function(song) { return !root.removals.hides(song) }) : service.playlistItems
  }
  readonly property var list: Api.filteredSorted(songs, filter, sort)
  // --- songs and playlists of this computer ------------------------------------
  property var localSongs: []
  property bool localLoading: false
  property int localRead: -1
  function loadLocal() {
    if (localLoading) return
    localLoading = true
    var turn = WinampLibrary.revision
    WinampLibrary.ask({ "do": "local" }, function(ok, data) {
      root.localLoading = false
      if (ok) { root.localSongs = data; root.localRead = turn }
      if (turn !== WinampLibrary.revision && root.kind === "local") root.loadLocal()
    })
  }
  property var mixed: null
  property var mixedSongs: []
  property bool mixedLoading: false
  property int mixedSerial: 0
  function loadMixed(then) {
    if (!mixed) return
    var turn = ++mixedSerial
    mixedLoading = true
    WinampLibrary.ask({ "do": "playlist", id: mixed.id }, function(ok, data, error) {
      if (turn !== root.mixedSerial) return
      root.mixedLoading = false
      if (ok) { root.mixedSongs = data.tracks; root.mixed = data } else WinampEngine.problem(error)
      if (then) then(ok)
    })
  }
  Connections {
    target: WinampLibrary
    function onRevisionChanged() { if (root.active && root.kind === "local") root.loadLocal() }
    // A playlist that was changed elsewhere, as omamp does.
    function onPlaylistsChanged() {
      if (root.kind !== "mix" || !root.mixed) return
      var now = WinampLibrary.playlists.find(function(one) { return one.id === root.mixed.id })
      if (!now) { if (root.view === "pl" && root.active) root.go("lib") }
      else if (now.total !== root.mixedSongs.length && !root.mixedLoading) root.loadMixed()
    }
  }
  // The list holds songs from more than one place, so each row says where from.
  readonly property var sources: {
    var seen = ({}), count = 0, from = view === "find" ? found : list
    for (var i = 0; i < from.length && count < 2; i++) { var one = WinampLibrary.sourceOf(from[i]); if (!seen[one]) { seen[one] = true; count++ } }
    return count
  }
  // What a list that is empty says when there is no Spotify to fill it.
  readonly property bool spotifyList: kind === "playlist" || kind === "detail" || kind === "episodes"
  readonly property bool more: !!service && connected && (kind === "liked" ? service.savedTracksNext !== ""
    : kind === "episodes" ? service.savedEpisodesNext !== "" : kind === "playlist" ? service.playlistItemsNext !== ""
    : kind === "detail" ? (artist ? service.artistSongsNext !== "" : service.detailNext !== "") : false)
  readonly property bool loading: own ? WinampHistory.loading : kind === "local" ? localLoading && !localSongs.length : kind === "mix" ? mixedLoading && !mixedSongs.length
    : kind === "queue" && WinampEngine.session ? false : !!service && (kind === "liked" ? service.savedTracksLoading
    : kind === "episodes" ? service.savedEpisodesLoading : kind === "queue" ? service.queueLoading
    : kind === "playlist" ? service.playlistItemsLoading : artist ? service.artistSongsLoading : service.detailLoading)
  readonly property string likedUri: service && service.currentUserId ? "spotify:user:" + service.currentUserId + ":collection" : ""
  readonly property string uri: kind === "liked" ? likedUri : kind === "local" ? "local" : item ? String(item.uri || "") : ""
  readonly property string name: kind === "liked" ? "Liked Songs" : kind === "queue" ? "Queue" : kind === "local" ? "Local Music"
    : kind === "episodes" ? "Saved Episodes" : kind === "h-top" ? "Top Played" : kind === "h-recent" ? "Recently Played" : kind === "h-rated" ? "Top Rated" : item ? String(item.name || "") : "Playlist"
  readonly property int count: kind === "queue" && WinampEngine.session ? WinampEngine.upcomingCount : item && !artist && kind !== "mix" && item.total > songs.length ? item.total : songs.length
  readonly property bool queueEditable: kind === "queue" && (WinampEngine.session || connected && !!service && service.hasMedia && (service.queue || []).length > 0)
  readonly property bool editable: kind === "mix" ? !!item : kind === "queue" ? queueEditable : kind === "playlist" && !!item && !!service && (service.currentUserId, service.playlistEditable(item))
  readonly property string empty: !service ? "Spotify is unavailable." : loading ? "Loading…"
    : filter.trim() !== "" ? "No songs match “" + filter.trim() + "”."
    : kind === "local" ? (WinampLibrary.scanning ? WinampLibrary.scanNote || "Looking for music…" : WinampLibrary.folders.length ? "No music in your folders yet. ADD brings in songs, or drop them here."
      : "Drop songs or a folder here, or add a music folder in SET.")
    : kind === "mix" ? "This playlist is empty. Drop songs here, paste a YouTube link, or use Add to playlist… on any song."
    : spotifyList && !connected ? "Connect Spotify in SET to see this list."
    : kind === "h-rated" ? "Give a song stars in NOW PLAYING and it turns up here." : own ? "Songs you play turn up here."
    : kind === "queue" ? "Nothing is queued to play next." : kind === "liked" ? "No liked songs yet."
    : kind === "playlist" ? (item ? String(service.playlistItemsEmptyMessage || "This playlist is empty.") : "Pick a playlist in LIB.")
    : kind === "detail" && service.detailMessage ? service.detailMessage : "Nothing here."
  function loadMore() {
    if (!service || !more || loading) return
    if (kind === "liked") service.loadLibrary("tracks", true)
    else if (kind === "episodes") service.loadLibrary("episodes", true)
    else if (kind === "playlist") service.loadMorePlaylistItems()
    else if (artist) service.loadMoreArtistSongs()
    else service.loadMoreDetail()
  }

  // The list Spotify says it is playing from.
  readonly property string playingFrom: WinampEngine.session && WinampEngine.from ? WinampEngine.from : service && service.remotePlayback ? String(service.remotePlayback.contextUri || "") : ""
  readonly property string currentUri: WinampEngine.session ? WinampEngine.parked ? "" : WinampEngine.current ? String(WinampEngine.current.uri) : "" : service ? String(service.currentUri || "") : ""

  // --- picking ----------------------------------------------------------------
  function keyOf(song) { return song.uri + "#" + (Number.isInteger(song.playlistPosition) ? song.playlistPosition : "") }
  readonly property var chosen: {
    var picks = picked, from = view === "find" ? found : list
    return from.filter(function(song) { return picks[keyOf(song)] === true })
  }
  // What a search found, one source after the other; each part keeps its place in `found`.
  readonly property var foundOnSpotify: service && connected && wants("spotify") ? service.searchItems("track") : []
  readonly property var foundHere: wants("local") ? localFound : []
  readonly property var foundOnYouTube: wants("youtube") ? tubeFound : []
  readonly property var found: foundHere.length || foundOnYouTube.length ? foundHere.concat(foundOnSpotify, foundOnYouTube) : foundOnSpotify
  property int anchor: -1
  function pick(index, modifiers) {
    var from = view === "find" ? found : list, song = from[index]
    if (!song) return
    var next = ({})
    if (modifiers & Qt.ShiftModifier && anchor >= 0) {
      for (var i = Math.min(anchor, index); i <= Math.max(anchor, index) && i < from.length; i++) next[keyOf(from[i])] = true
      picked = next
      return
    }
    if (modifiers & Qt.ControlModifier) {
      for (var key in picked) next[key] = true
      if (next[keyOf(song)]) delete next[keyOf(song)]
      else next[keyOf(song)] = true
    } else next[keyOf(song)] = true
    anchor = index
    picked = next
  }
  function pickAll(how) {
    var from = view === "find" ? found : list, next = ({})
    if (how !== "none") for (var i = 0; i < from.length; i++)
      if (how === "all" || !picked[keyOf(from[i])]) next[keyOf(from[i])] = true
    picked = next
  }
  function seconds(items) {
    var total = 0
    for (var i = 0; i < items.length; i++) total += (Number(items[i].durationMs) || 0) / 1000
    return Math.floor(total)
  }
  function clock(value) {
    var all = Math.max(0, Math.floor(value)), h = Math.floor(all / 3600), m = Math.floor(all / 60) % 60, s = all % 60
    return h ? h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s : m + ":" + (s < 10 ? "0" : "") + s
  }
  // "picked/all", with a + while songs are still to come, as the program wrote it.
  readonly property string times: clock(seconds(chosen)) + "/" + clock(seconds(view === "find" ? found : list)) + (more && view !== "find" ? "+" : "")

  // --- going places -----------------------------------------------------------
  // The panel keeps its own idea of the open page, so the next skin and the next start
  // open on it. `steering` marks changes that come from here.
  property bool steering: false
  function steer(tab) {
    if (!panel || !panel.accountConnected || panel.currentTab === tab) return
    steering = true
    panel.chooseTab(tab)
    steering = false
  }
  function fresh() {
    filter = ""
    filtering = false
    naming = false
    namingSongs = null
    sort = "default"
    picked = ({})
    anchor = -1
    menu = null
  }
  function enter(next, part) {
    view = next
    sub = part || ""
    opened = ""
    menu = null
    naming = false
    if (next !== "find" && next !== "pl") picked = ({})
    Skin.setWinamp({ winampShowPl: true, winampShadePl: false })
    shown()
  }
  function findPlaylist(targetUri) {
    if (!service || !targetUri) return null
    if (service.selectedPlaylist && service.selectedPlaylist.uri === targetUri) return service.selectedPlaylist
    var lists = [service.playlists || [], service.discoverPlaylists || []]
    for (var l = 0; l < lists.length; l++)
      for (var i = 0; i < lists[l].length; i++)
        if (lists[l][i] && lists[l][i].uri === targetUri) return lists[l][i]
    if (service.lastRadioPlaylist && service.lastRadioPlaylist.uri === targetUri) return service.lastRadioPlaylist
    return null
  }
  function openPlaying() {
    if (!service) return false
    if (WinampEngine.session) {
      var from = WinampLibrary.playlists.find(function(one) { return one.uri === WinampEngine.from })
      if (from) { if (kind !== "mix" || !item || item.id !== from.id || view !== "pl") openItem(from); return true }
      var which = WinampEngine.from === "local" ? "local" : "queue"
      if (kind !== which || view !== "pl") openSongs(which)
      return true
    }
    if (!connected) {
      if (view !== "pl" && (kind !== "mix" || !item)) openSongs("local")
      else enter("pl")
      return true
    }
    var ctx = playingFrom
    if (ctx && ctx.indexOf("spotify:playlist:") === 0) {
      var pl = findPlaylist(ctx)
      if (pl) {
        var already = kind === "playlist" && item && item.uri === ctx
        var inPl = !already || !currentUri || !service.playlistItems.length
          || service.playlistItems.some(function(t) { return t.uri === currentUri })
        if (inPl) {
          if (already && view === "pl") return true
          remember(); fresh(); kind = "playlist"; steer("playlists")
          if (!already) service.openPlaylist(pl)
          enter("pl"); return true
        }
      }
      if (kind === "queue" && view === "pl") { if (!queueJumping) service.loadQueue(undefined, undefined, true); return true }
      remember(); fresh(); kind = "queue"; steer("queue"); if (!queueJumping) service.loadQueue(undefined, undefined, true); enter("pl"); return true
    }
    if (ctx && likedUri && ctx === likedUri) {
      var inLiked = !currentUri || !service.savedTracksLoaded
        || service.savedTracks.some(function(t) { return t.uri === currentUri })
      if (inLiked) {
        if (kind === "liked" && view === "pl") return true
        remember(); fresh(); kind = "liked"
        if (panel) panel.libraryType = "tracks"
        steer("library"); service.loadLibrary("tracks", false); enter("pl"); return true
      }
      if (kind === "queue" && view === "pl") { if (!queueJumping) service.loadQueue(undefined, undefined, true); return true }
      remember(); fresh(); kind = "queue"; steer("queue"); if (!queueJumping) service.loadQueue(undefined, undefined, true); enter("pl"); return true
    }
    if (ctx && ctx.indexOf("spotify:album:") === 0 && service.detailItem && service.detailItem.uri === ctx) {
      if (kind === "detail" && view === "pl") return true
      remember(); fresh(); kind = "detail"; enter("pl"); return true
    }
    if (currentUri || (service.queue && service.queue.length > 0)) {
      if (kind === "queue" && view === "pl") { if (!queueJumping) service.loadQueue(undefined, undefined, true); return true }
      remember(); fresh(); kind = "queue"; steer("queue"); if (!queueJumping) service.loadQueue(undefined, undefined, true); enter("pl"); return true
    }
    return false
  }
  function go(next, part) {
    if (!service) return
    part = part || ""
    if (next === "lib") {
      steer("library")
      if (!connected) part = ""
      else service.loadSidebarPlaylists()
      if (!connected) WinampLibrary.refresh()
      else if (part === "albums" || part === "artists" || part === "shows") service.loadLibrary(part, false)
      else service.loadLibrary("tracks", false)
    } else if (next === "disc") {
      steer(part === "foryou" ? "home" : "discover")
      if (!connected) { }
      else if (part === "foryou") { service.loadLibrary("albums", false); service.loadLibrary("tracks", false) }
      else service.openView("discover", false)
    } else if (next === "find") steer("search")
    else if (next === "set") steer("setup")
    else if (next === "pl") {
      if (openPlaying()) return
      if (kind === "playlist" && !service.selectedPlaylist) { openSongs("liked"); return }
    }
    enter(next, part)
    if (next === "find") { searchMore(); searchWanted() }
  }
  // From the mini player's own keys: straight to the window that key stands for.
  function arrive(where) {
    if (!service) return
    if (where === "art") Skin.setWinamp({ winampShowArt: true, winampShadeArt: false })
    else if (where === "eq") Skin.setWinamp({ winampShowEq: true, winampShadeEq: false })
    else if (where === "stage") Skin.setWinamp({ winampShowStage: true, winampShadeStage: false })
    else if (where === "find") go("find")
    else if (where === "pl") {
      Skin.setWinamp({ winampShowPl: true, winampShadePl: false })
      if (view !== "pl" && !panel.restoredPlaylistId) go("pl")
    }
  }
  function remember() { if (view !== "pl") back = { view: view, sub: sub } }
  function openSongs(which) {
    remember()
    fresh()
    kind = which
    if (which === "local") { steer("library"); if (localRead !== WinampLibrary.revision || !localSongs.length) loadLocal() }
    else if (which === "queue") { steer("queue"); if (service && connected && !WinampEngine.session && !queueJumping) service.loadQueue() }
    else if (own) { steer("library"); WinampHistory.refresh() }
    else {
      if (panel) panel.libraryType = which === "episodes" ? "episodes" : "tracks"
      steer("library")
      if (service && connected) service.loadLibrary(which === "episodes" ? "episodes" : "tracks", false)
    }
    enter("pl")
  }
  // Opens a playlist, an album, an artist or a show in place.
  function openItem(thing, play) {
    if (!thing || !service) return
    if (thing.kind !== "context") { playSong(thing, [thing], ""); return }
    if (thing.type === "artist" && !thing.id) {
      service.resolveArtist(thing.name, function(found) { if (found) root.openItem(found, play) })
      return
    }
    if (thing.own) {
      var other = !mixed || mixed.id !== thing.id
      remember()
      fresh()
      if (other) { mixedSongs = []; mixed = thing }
      kind = "mix"
      steer("library")
      loadMixed(function(ok) { if (ok && play && root.mixed.id === thing.id && root.mixedSongs.length) WinampEngine.playList(root.mixedSongs, 0, thing.uri) })
      enter("pl")
      return
    }
    remember()
    fresh()
    if (thing.type === "playlist") {
      kind = "playlist"
      steer("playlists")
      service.openPlaylist(thing)
      enter("pl")
    } else {
      kind = "detail"
      steering = true
      panel.openItem(thing)
      steering = false
      if (thing.type === "artist") enter("lib", "artist")
      else enter("pl")
    }
    if (play) panel.activateMedia(thing)
  }
  function goBack() {
    if (menu) { menu = null; return true }
    if (view === "pl" || view === "lib" && sub !== "") {
      var to = view === "pl" ? back : { view: "lib", sub: "" }
      go(to.view, to.sub)
      return true
    }
    return false
  }
  // The panel went somewhere by itself: a start, a link from the bar, a new radio.
  function follow() {
    if (steering || !panel || !service) return
    var tab = panel.currentTab
    if (tab === "login") return
    fresh()
    back = { view: "lib", sub: "" }
    if (!connected) {
      if (kind !== "mix" || !item) kind = WinampEngine.session && WinampEngine.from !== "local" ? "queue" : "local"
      if (kind === "local") loadLocal()
      view = WinampEngine.session ? "pl" : "lib"
      sub = ""
      shown()
      return
    }
    if (tab === "playlists") { kind = "playlist"; view = service.selectedPlaylist || panel.restoredPlaylistId ? "pl" : "lib"; sub = "" }
    else if (tab === "detail") {
      if (service.detailItem && service.detailItem.type === "playlist") { openItem(service.detailItem); return }
      kind = "detail"
      view = artist ? "lib" : "pl"
      sub = artist ? "artist" : ""
    } else if (tab === "queue") { kind = "queue"; view = "pl"; sub = "" }
    else if (tab === "library") { kind = "liked"; view = "lib"; sub = ""; service.loadSidebarPlaylists() }
    else if (tab === "home" || tab === "discover") {
      view = "disc"
      sub = tab === "home" ? "foryou" : ""
      if (sub) service.loadLibrary("albums", false)
    } else if (tab === "search") { view = "find"; sub = ""; searchMore() }
    else { view = "set"; sub = ""; if (tab === "devices") service.loadDevices(null, undefined, true) }
    shown()
  }
  Connections {
    target: root.panel
    ignoreUnknownSignals: true
    function onCurrentTabChanged() { if (!root.steering && root.panel.opened) Qt.callLater(root.follow) }
  }
  // An artist's page is known only once Spotify has answered.
  onArtistChanged: if (artist && view === "pl") { view = "lib"; sub = "artist" }

  // --- search: songs first, then albums, playlists and artists ----------------
  readonly property string query: panel ? panel.searchText : ""
  function search(text) {
    panel.searchText = text
    picked = ({})
    wait.stop()
    searchHere()
    if (!connected) return
    if (text.trim() === "") service.clearSearch()
    else { service.cancelSearch(false); wait.restart() }
  }
  function searchNow() { wait.stop(); if (tubeWait.running) { tubeWait.stop(); searchTube() } searchMore(true) }
  // Which sources a search looks in: "all", "local", "youtube" or "spotify".
  property string findSource: "all"
  readonly property var findSources: [["all", "ALL"], ["local", "LOCAL"]].concat(WinampLibrary.youtube ? [["youtube", "YT"]] : [], connected ? [["spotify", "SPOTIFY"]] : [])
  function wants(source) { return (findSource === "all" || findSource === source) && (source !== "youtube" || WinampLibrary.youtube) }
  function lookIn(source) { findSource = source; picked = ({}); opened = ""; searchHere(); searchMore() }
  property var localFound: []
  property var tubeFound: []
  property bool tubeLoading: false
  property string tubeError: ""
  property string localTerm: ""
  property string tubeTerm: ""
  property int tubeAsk: 0
  // This computer answers while you type; YouTube is asked once you pause.
  function searchHere() {
    var term = query.trim(), link = WinampLibrary.link(term)
    if (term === "" || link || !wants("local")) { localTerm = ""; localFound = [] }
    else if (term !== localTerm) {
      localTerm = term
      WinampLibrary.ask({ "do": "search", text: term, limit: 60 }, function(ok, data) { if (ok && term === root.localTerm) root.localFound = data })
    }
    if (term === tubeTerm && term !== "") return
    if (tubeAsk) WinampLibrary.drop(tubeAsk)
    tubeAsk = 0
    tubeTerm = ""
    tubeFound = []
    tubeLoading = false
    tubeError = ""
    tubeWait.stop()
    if (wants("youtube") && (link || term.length >= 3)) { tubeLoading = true; tubeWait.interval = link ? 50 : 700; tubeWait.restart() }
  }
  Timer { id: tubeWait; onTriggered: root.searchTube() }
  function searchTube() {
    var term = query.trim(), link = WinampLibrary.link(term)
    if (term === "" || tubeTerm === term) return
    tubeTerm = term
    tubeLoading = true
    tubeAsk = WinampLibrary.ask(link ? { "do": "yt-look", url: link, quality: WinampLibrary.quality } : { "do": "yt-search", text: term, limit: 12 }, function(ok, data, error) {
      root.tubeAsk = 0
      root.tubeLoading = false
      root.tubeError = ok ? "" : error
      if (!ok) return
      if (!link) root.tubeFound = data
      else if (data.kind === "song") { WinampEngine.sound(data); root.tubeFound = [data.song] }
      else { root.tubeFound = data.song ? [data.song] : []; WinampEngine.offer = data }
    })
  }
  Timer { id: wait; interval: Api.SEARCH_DEBOUNCE_MS; onTriggered: root.searchMore() }
  function searchMore(again) {
    if (!service || !panel || view !== "find" && !again) return
    searchHere()
    if (!connected || !wants("spotify") || WinampLibrary.link(query)) return
    var term = query.trim()
    if (term === "" || service.searchLoading && service.searchQuery === term) return
    if (service.searchError !== "" && !again && service.searchQuery === term) return
    var kinds = ["track", "album", "playlist", "artist"], done = service.searchResultQuery === term ? service.searchLoadedTypes : ({})
    for (var i = 0; i < kinds.length; i++) if (done[kinds[i]] !== true) { service.search(term, kinds[i]); return }
  }
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onSearchLoadingChanged() { if (root.active && !root.service.searchLoading && root.view === "find") Qt.callLater(root.searchMore) }
    function onCurrentUriChanged() { if (root.active) Qt.callLater(root.freshQueue) }
    function onPlaylistActionBusyChanged() { if (!root.service.playlistActionBusy) Qt.callLater(root.addNext) }
    function onLyricsPluginOpened(surface) { root.lyricsPrompt = false; singing.again() }
  }
  // "Up next" needs the queue; ask once for each song.
  function freshQueue() {
    if (queueJumping || WinampEngine.session) return
    if (service && service.accountConnected && Skin.winampShowArt && !Skin.winampShadeArt) service.loadQueue(undefined, undefined, true)
  }
  onActiveChanged: if (active) { follow(); freshQueue() } else { menu = null; lyricsPrompt = false; stageFull = false }

  // --- playing ------------------------------------------------------------------
  readonly property bool playing: !!panel && panel.shownPlaying
  // It can be heard: what dances to the song waits for this.
  readonly property bool sounding: playing && !(player && player.loading === true)
  readonly property bool hasTrack: !!player && !!(player.title || player.lastPlayedItem)
  readonly property var idle: player ? player.lastPlayedItem : null
  readonly property string title: Api.idleMediaText(player ? player.title : "", idle, "name", "")
  readonly property string by: Api.idleMediaText(player ? player.artist : "", idle, "subtitle", "")
  readonly property string album: player ? String(player.album || idle && idle.album || "") : ""
  readonly property string art: player && player.artworkEnabled ? Api.idleMediaText(player.artUrl, idle, "imageUrl", "") : ""
  // Where the song playing stands in the open list, from 1; 0 when it is not in it.
  readonly property int position: {
    if (currentUri) for (var i = 0; i < list.length; i++) if (list[i].uri === currentUri) return i + 1
    return 0
  }
  readonly property string song: (by && title ? by + " - " : "") + title
  readonly property string length: player && player.lengthSeconds > 0 ? clock(player.lengthSeconds) : ""
  readonly property string marquee: !title ? "OMAMP"
    : (position ? position + ". " : "") + song + (length ? " (" + length + ")" : "")
  // The rolled-up playlist window. NOW PLAYING already names the song when it is open, so
  // this strip says which list and where in it; alone, it names the song as Winamp did.
  readonly property string strip: Skin.winampShowArt || !title
    ? name + " \u00b7 " + (position ? position + "/" : "") + count
    : (position ? position + ". " : "") + song
  // Good and bad news takes the title's place for a moment, as in the program.
  readonly property string note: Skin.wszNote || WinampEngine.note || (service ? service.lastError || service.statusMessage : "")
  property int noteTick: 0
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onOperationFailed() { root.noteTick++ }
  }
  Connections {
    target: WinampEngine
    function onNoteTickChanged() { root.noteTick++ }
    function onSessionChanged() {
      if (WinampEngine.session) root.cancelQueueJump()
      else if (root.active && root.kind === "queue" && root.connected) root.service.loadQueue(undefined, undefined, true)
    }
    // A YouTube playlist asks what to do with it on top of the lower window.
    function onOfferChanged() { if (WinampEngine.offer) root.showOffer() }
    // And while a link is looked at, that window says so.
    function onAskingChanged() { if (WinampEngine.asking && root.active) root.showOffer() }
  }
  function showOffer() {
    if (view === "set") go("pl")
    Skin.setWinamp({ winampShowPl: true, winampShadePl: false })
  }
  readonly property var upNext: {
    if (WinampEngine.session) return WinampEngine.upcoming[0] || null
    var q = service && service.queueLoaded ? service.queue : []
    for (var i = 0; i < q.length; i++) if (q[i].uri !== currentUri) return q[i]
    return null
  }
  // --- jumping to a song further down Spotify's queue ----------------------------
  // PUT /me/player/play does not consume Spotify's manual queue, so clicking row k
  // in Queue via playItem leaves earlier queued songs on Spotify's server and refills
  // them on the next loadQueue(). Stepping forward k + 1 times consumes them cleanly.
  property bool queueJumping: false
  property int queueJumpSerial: 0
  property int queueJumpLeft: 0
  property bool queueJumpLocal: false
  function cancelQueueJump() {
    queueJumpSerial++
    queueJumping = false
    queueJumpLeft = 0
    queueJumpStepTimer.stop()
    queueJumpSettleTimer.stop()
  }
  function finishQueueJump(serial) {
    if (serial !== queueJumpSerial) return
    queueJumping = false
    queueJumpLeft = 0
    if (!service) return
    service.loadPlaybackState()
    service.loadQueue(undefined, undefined, true)
    queueJumpSettleTimer.restart()
  }
  function stepQueueJump(serial) {
    if (serial !== queueJumpSerial || !service) return
    if (queueJumpLeft <= 0) { finishQueueJump(serial); return }
    queueJumpLeft--
    if (queueJumpLocal) {
      service.next()
      if (queueJumpLeft > 0) queueJumpStepTimer.restart()
      else finishQueueJump(serial)
      return
    }
    var leftAfter = queueJumpLeft
    service.apiAction("POST", "/me/player/next", service.controlQuery(), null, "", function(ok) {
      if (serial !== root.queueJumpSerial) return
      if (!ok) { root.finishQueueJump(serial); return }
      if (leftAfter > 0) queueJumpStepTimer.restart()
      else root.finishQueueJump(serial)
    })
  }
  function jumpInQueue(song) {
    if (!service || !song) return false
    var q = service.queue || []
    var qIdx = -1
    for (var i = 0; i < q.length; i++) if (q[i] === song) { qIdx = i; break }
    if (qIdx < 0 && song.uri) for (var j = 0; j < q.length; j++) if (q[j] && q[j].uri === song.uri) { qIdx = j; break }
    if (qIdx < 0) return false
    cancelQueueJump()
    var steps = qIdx + 1
    var serial = queueJumpSerial
    if (steps === 1) {
      service.next()
      queueJumpSettleTimer.restart()
      return true
    }
    service.queue = q.slice(steps)
    service.queueLoaded = true
    queueJumping = true
    queueJumpLeft = steps
    queueJumpLocal = !!service.sonosControlAvailable
      || (!service.useRemotePlayback && !!service.hasLocalPlayer && !!service.activePlayer && !!service.activePlayer.canGoNext)
    stepQueueJump(serial)
    return true
  }
  Timer {
    id: queueJumpStepTimer
    interval: root.queueJumpLocal ? 150 : 90
    repeat: false
    onTriggered: root.stepQueueJump(root.queueJumpSerial)
  }
  Timer {
    id: queueJumpSettleTimer
    interval: 650
    repeat: false
    onTriggered: {
      if (!root.service || root.queueJumping) return
      root.service.loadPlaybackState()
      root.service.loadQueue(undefined, undefined, true)
    }
  }
  function playSong(song, from, context) {
    if (!song || !panel) return
    cancelQueueJump()
    if (!from.length) from = [song]
    // Spotify's own liked songs play as its collection, whatever else stands above them.
    if (kind === "liked" && view === "pl" && WinampLibrary.sourceOf(song) === "spotify") from = from.filter(function(one) { return WinampLibrary.sourceOf(one) === "spotify" })
    if (WinampEngine.playList(from, Math.max(0, from.indexOf(song)), view !== "find" && (kind === "local" || kind === "mix") ? uri : "")) return
    if (!connected) { WinampEngine.problem("Connect Spotify in SET to play this song"); return }
    var custom = Api.playbackUsesVisibleOrder(context, filter, sort)
    // Filtered/sorted Liked Songs still plays inside the Liked Songs collection at this track's URI.
    if (custom && kind === "liked" && context) {
      panel.activateMedia(song, [], context, "")
      return
    }
    panel.activateMedia(song, from, custom ? "" : context, custom ? Api.visibleOrderPlaybackMessage(from.length) : "")
  }
  function playAt(index) {
    if (view === "find") {
      var hit = found[index]
      playSong(hit, hit ? [hit] : [], "")
    } else if (kind === "queue" && WinampEngine.session) {
      if (list[index]) WinampEngine.jump(list[index].playlistPosition)
    } else if (kind === "queue") {
      if (!jumpInQueue(list[index])) playSong(list[index], list, "")
    } else playSong(list[index], list, artist ? "" : uri)
  }
  function playList() {
    if (item && !artist && kind !== "mix" && filter.trim() === "" && sort === "default") panel.activateMedia(item)
    else if (list.length) playAt(0)
  }
  function deck(key) {
    if (!service || !panel) return
    if (key !== "eject") cancelQueueJump()
    if (key === "prev") player.previous()
    else if (key === "next") player.next()
    else if (key === "play") {
      if (playing) return
      if (WinampEngine.session || connected) panel.togglePlayback()
      else if (list.length && view !== "find") playAt(0)
      else WinampEngine.playAny()
    }
    else if (key === "pause") panel.togglePlayback()
    else if (key === "stop") { if (playing) panel.togglePlayback(); player.seekSeconds(0) }
    else if (key === "eject") view === "find" && Skin.winampShowPl && !Skin.winampShadePl ? go("pl") : go("find")
  }

  // --- what is brought in: files, folders and links ------------------------------
  // On an open playlist of your own it goes in there; else into the queue, or `usual`.
  readonly property bool ownOpen: view === "pl" && kind === "mix" && !!item
  function into(usual) {
    if (!ownOpen) return usual
    var to = item
    return function(songs) { root.addHere(songs, to) }
  }
  function bring(paths, how) {
    var before = WinampEngine.session
    WinampEngine.take(paths, how)
    if (how === "queue" && !before) showQueue = true
  }
  // Songs queued on an empty player: show them.
  property bool showQueue: false
  Connections {
    target: WinampEngine
    function onTakingChanged() { if (!WinampEngine.taking) Qt.callLater(root.arrived) }
  }
  function arrived() { if (showQueue && active && WinampEngine.session && !(view === "pl" && kind === "queue")) openSongs("queue"); showQueue = false }
  property bool pasteQueued: false
  Process {
    id: clipRead
    command: ["sh", "-c", "out=$(wl-paste --no-newline --type text/plain 2>/dev/null); if [ -n \"$out\" ]; then printf '%s' \"$out\"; else wl-paste --no-newline --type text/uri-list 2>/dev/null || wl-paste --no-newline 2>/dev/null; fi"]
    stdout: StdioCollector { id: clipOut }
    onExited: function(code) {
      var text = code === 0 && clipOut.text ? String(clipOut.text) : String(Quickshell.clipboardText || "")
      root.pasteText(text)
      if (root.pasteQueued) {
        root.pasteQueued = false
        clipRead.running = true
      }
    }
  }
  function paste(overrideText) {
    if (typeof overrideText === "string") { pasteText(overrideText); return }
    if (clipRead.running) { pasteQueued = true; return }
    clipRead.running = true
  }
  function pasteText(text) {
    var raw = String(text || "").trim()
    if (!raw) { WinampEngine.say("Copy a YouTube link or a song first"); return }
    var lines = raw.split(/[\r\n]+/).map(function(line) { return line.trim() }).filter(function(line) { return line !== "" && line[0] !== "#" })
    var links = lines.map(WinampLibrary.link).filter(function(one) { return one !== "" })
    if (links.length) {
      var how = into("idle")
      links.forEach(function(link) { WinampEngine.takeLink(link, how) })
      return
    }
    var files = WinampLibrary.paths(lines.slice(0, 2000))
    if (files.length) bring(files, into("queue"))
    else WinampEngine.say("Copy a YouTube link or a song first")
  }
  function answerOffer(what) {
    var offer = WinampEngine.offer
    if (!offer) return
    if (what === "all") { WinampEngine.offer = Object.assign({}, offer, { song: null }); return }
    WinampEngine.nextOffer()
    if (what === "song") WinampEngine.receive([offer.song], offer.how || "idle")
    else if (what === "play") WinampEngine.playList(offer.tracks, 0, "")
    else if (what === "queue") WinampEngine.receive(offer.tracks, typeof offer.how === "function" ? offer.how : "queue", true)
    else if (what === "save") keepList(offer.title, offer.tracks, "youtube", offer.url)
  }
  function keepList(name, tracks, kind, url, then) {
    WinampLibrary.ask({ "do": "create", name: name, tracks: tracks.map(WinampEngine.bare), kind: kind || "mixed", url: url || "" }, function(ok, made, error) {
      if (!ok) { WinampEngine.problem(error); return }
      WinampLibrary.refresh()
      WinampEngine.say("Saved “" + made.name + "”")
      if (then) then(made)
    })
  }
  // Spotify's playlists hold only Spotify's songs. A song from elsewhere goes into a copy of the
  // playlist kept here, made the first time and used again after that.
  property var copying: ({})
  function copyOf(playlist) { return WinampLibrary.playlists.find(function(one) { return one.sourceUrl === playlist.uri }) || null }
  function addToCopy(songs, playlist) {
    var uri = String(playlist.uri), name = String(playlist.name || "Playlist"), have = copyOf(playlist)
    if (copying[uri]) { copying[uri] = copying[uri].concat(songs); return }
    if (have) { addHere(songs, have, name); return }
    copying[uri] = songs.slice()
    WinampEngine.say("Copying “" + name + "” from Spotify…")
    collect("/playlists/" + encodeURIComponent(String(playlist.id)) + "/items", true, [], function(tracks, wrong) {
      if (wrong) { delete root.copying[uri]; WinampEngine.problem(wrong); return }
      var first = root.copying[uri], count = first.length
      WinampLibrary.ask({ "do": "create", name: name.slice(0, 90) + " (mixed)", tracks: tracks.concat(first).map(WinampEngine.bare), kind: "mixed", url: uri }, function(ok, made, error) {
        if (!ok) { delete root.copying[uri]; WinampEngine.problem(error); return }
        WinampEngine.say("Added to mixed copy of “" + name + "”")
        WinampLibrary.refresh(function() {
          var late = root.copying[uri].slice(count)
          delete root.copying[uri]
          if (late.length) root.addHere(late, made, name)
        })
      })
    })
  }
  // Every song of a Spotify playlist, page after page; done(songs, what went wrong).
  function collect(path, first, had, done) {
    service.apiAction("GET", path, first ? { limit: 50 } : null, null, "", function(ok, data) {
      if (!ok || !data || !Array.isArray(data.items)) { done([], "Spotify does not share the songs of this playlist, so it cannot be copied"); return }
      var page = Api.normalizePage(data, function(one) { return Api.normalizeTrack(one, 96) }), all = had.concat(page.items)
      if (page.next && all.length >= 10000) done([], "This playlist is too large to copy")
      else if (page.next) root.collect(page.next, false, all, done)
      else done(all, "")
    })
  }
  function addHere(songs, playlist, copied) {
    undos = []
    WinampLibrary.ask({ "do": "add", id: playlist.id, tracks: songs.map(WinampEngine.bare) }, function(ok, line, error) {
      if (!ok) { WinampEngine.problem(error); return }
      WinampEngine.say(copied ? "Added to mixed copy of “" + copied + "”" : "Added " + (songs.length === 1 ? songs[0].name : songs.length + " songs") + " to “" + line.name + "”")
      WinampLibrary.refresh()
      if (root.mixed && root.mixed.id === line.id) root.loadMixed()
    })
  }

  // --- taking back what was changed here -----------------------------------------
  property var undos: []
  readonly property int undoCount: undos.length + (removals ? removals.count : 0)
  function canUndo(act) { undos = undos.concat([act]).slice(-20); undoEnd.restart() }
  Timer { id: undoEnd; interval: 20000; onTriggered: root.undos = [] }

  // --- changing playlists -------------------------------------------------------
  property var adding: []
  function addTo(items, playlist) {
    if (playlist.own) { addHere(items, playlist); return }
    if (!allSpotify(items)) { addToCopy(items, playlist); return }
    adding = adding.concat(items.map(function(song) { return { song: song, playlist: playlist } }))
    addNext()
  }
  function allSpotify(songs) { return songs.every(function(song) { return WinampLibrary.sourceOf(song) === "spotify" }) }
  function addNext() {
    if (!service || service.playlistActionBusy || !adding.length) return
    var job = adding[0]
    adding = adding.slice(1)
    service.addItemToPlaylist(job.song, job.playlist)
  }
  function remove(items) {
    if (!editable || !items.length) return
    if (kind === "queue") {
      var kept = null
      if (WinampEngine.session) {
        kept = WinampEngine.takeOut(items.map(function(song) { return song.playlistPosition }))
      } else {
        var q = service ? (service.queue || []) : [], indices = []
        items.forEach(function(song) {
          var idx = q.indexOf(song)
          if (idx < 0 && song && song.uri) {
            for (var i = 0; i < q.length; i++) if (q[i] && q[i].uri === song.uri && indices.indexOf(i) < 0) { idx = i; break }
          }
          if (idx >= 0 && indices.indexOf(idx) < 0) indices.push(idx)
        })
        if (indices.length) kept = WinampEngine.takeOutSpotify(indices)
      }
      if (kept) canUndo(function() { WinampEngine.putBack(kept) })
      picked = ({})
      return
    }
    if (kind === "mix") { removeHere(items); return }
    if (!removals) return
    items.forEach(function(song) { root.removals.add(song, root.item) })
    picked = ({})
  }
  function clearQueue() {
    var kept = WinampEngine.clearQueue()
    if (!kept) return
    picked = ({})
    canUndo(function() { WinampEngine.putBack(kept) })
  }
  function removeHere(items) {
    var list = mixed, before = mixedSongs.map(WinampEngine.bare), gone = ({})
    items.forEach(function(song) { gone[song.playlistPosition] = true })
    picked = ({})
    mixedSongs = mixedSongs.filter(function(song) { return !gone[song.playlistPosition] }).map(WinampEngine.placed)
    WinampLibrary.ask({ "do": "remove", id: list.id, places: items.map(function(song) { return { at: song.playlistPosition, uri: song.uri } }) }, function(ok, data, error) {
      if (!ok) WinampEngine.problem(error)
      WinampLibrary.refresh()
    })
    canUndo(function() {
      WinampLibrary.ask({ "do": "replace", id: list.id, tracks: before }, function(ok, data, error) {
        if (!ok) WinampEngine.problem(error)
        WinampLibrary.refresh()
        if (root.mixed && root.mixed.id === list.id) root.loadMixed()
      })
    })
  }
  function undo() {
    if (undos.length) { var act = undos[undos.length - 1]; undos = undos.slice(0, -1); act() }
    else if (panel) panel.undoRemove()
  }
  // What the line at the top asks for: a name for a "playlist", for the "queue" or for a playlist
  // on "spotify", or a "link". `namingSongs` go into the new playlist.
  property string namingWhat: "playlist"
  property var namingSongs: null
  readonly property string namingHint: namingWhat === "link" ? "Paste YouTube song or playlist link…" : namingWhat === "queue" ? "Name for this queue" : namingWhat === "spotify" ? "Name of the new Spotify playlist" : "Name of the new playlist"
  function ask(what, songs) {
    naming = false
    namingWhat = what
    namingSongs = songs || null
    naming = true
  }
  // Changed my mind.
  function cancelNaming() { naming = false; namingSongs = null }
  function create(name) {
    var value = String(name || "").trim()
    if (!value) return
    if (namingWhat === "link") {
      var link = WinampLibrary.link(value)
      if (!link) { WinampEngine.problem("That is not a YouTube link"); return }
      naming = false
      WinampEngine.takeLink(link, into("idle"))
      return
    }
    if (namingWhat !== "spotify") {
      naming = false
      keepList(value, namingWhat === "queue" ? WinampEngine.wholeQueue() : namingSongs || [], "mixed", "", function(made) { if (root.active && root.namingWhat === "playlist" && !root.namingSongs) root.openItem(made); root.namingSongs = null })
      return
    }
    if (!service || service.playlistActionBusy) return
    naming = false
    service.createPlaylist(value, function(made) { if (made) root.openItem(made) })
  }
  function exportList(list) {
    WinampLibrary.pick("save", list.name + ".m3u8", function(paths, error) {
      if (error) { WinampEngine.problem(error); return }
      if (paths.length) WinampLibrary.ask({ "do": "export", id: list.id, path: paths[0] }, function(ok, data, error) {
        if (ok) WinampEngine.say("Saved " + data.path.split("/").pop())
        else WinampEngine.problem(error)
      })
    })
  }
  function deleteList(list) {
    WinampLibrary.ask({ "do": "delete", id: list.id }, function(ok, whole, error) {
      if (!ok) { WinampEngine.problem(error); return }
      if (root.mixed && root.mixed.id === list.id) { root.mixed = null; root.mixedSongs = []; if (root.view === "pl" && root.kind === "mix") root.go("lib") }
      WinampLibrary.refresh()
      WinampEngine.say("Deleted “" + whole.name + "”. Ctrl+Z brings it back")
      root.canUndo(function() { root.keepList(whole.name, whole.tracks, whole.mix, whole.sourceUrl) })
    })
  }
  function listChoices(list, from) {
    return [{ text: "Export .m3u8…", act: function() { root.exportList(list) } },
      { text: "Delete playlist", act: function() {
        var sure = [{ text: "Delete “" + list.name + "”", act: function() { root.deleteList(list) } }, { text: "Keep it", act: function() { } }]
        if (from) root.openMenu(from, sure, true)
        else root.menuAt(root.lastSpot.x, root.lastSpot.y, sure)
      } }]
  }
  function move(song, way) {
    if (kind === "queue") {
      if (WinampEngine.session) WinampEngine.move(song.playlistPosition, way)
      else {
        var qi = service && service.queue ? service.queue.indexOf(song) : -1
        if (qi >= 0) WinampEngine.moveSpotify(qi, way)
      }
      return
    }
    if (kind === "mix") {
      var from = song.playlistPosition, next = mixedSongs.map(WinampEngine.bare)
      next.splice(from + way, 0, next.splice(from, 1)[0])
      mixedSongs = next.map(WinampEngine.placed)
      picked = ({})
      undos = []
      WinampLibrary.ask({ "do": "move", id: mixed.id, at: from, to: from + way, uri: song.uri }, function(ok, data, error) { if (!ok) { WinampEngine.problem(error); root.loadMixed() } })
      return
    }
    var at = service.playlistItems.indexOf(song)
    if (at >= 0) service.movePlaylistItem(at, way, item, service.playlistItems.length)
  }
  function canMove(song, way) {
    if (!editable || filter.trim() !== "" || sort !== "default" || removals && removals.waiting.length) return false
    if (kind === "queue") {
      if (WinampEngine.session) return song.playlistPosition + way >= WinampEngine.first && song.playlistPosition + way < WinampEngine.entries.length
      var qi = service && service.queue ? service.queue.indexOf(song) : -1
      return qi >= 0 && qi + way >= 0 && qi + way < service.queue.length
    }
    if (kind === "mix") return song.playlistPosition + way >= 0 && song.playlistPosition + way < mixedSongs.length
    var at = service.playlistItems.indexOf(song)
    return at >= 0 && at + way >= 0 && at + way < service.playlistItems.length
  }

  // --- menus. `from` is the key they open from -----------------------------------
  function openMenu(from, items, right) {
    var at = from.mapToItem(null, 0, 0)
    menu = { items: chosenItems(items), x: right ? at.x + from.width : at.x, y: at.y + from.height, up: at.y, right: right === true }
  }
  function chosenItems(items) { return typeof items === "function" ? items : function() { return items } }
  function menuAt(x, y, items) { menu = { items: chosenItems(items), x: x, y: y } }
  function playlistChoices(songs) {
    var entry = function(playlist) { return { text: playlist.name, act: function() { root.addTo(songs, playlist) } } }
    return function() {
      // Your own take songs from anywhere; Spotify's take only its own, so others go into a copy.
      var out = [{ text: "New playlist…", act: function() { if (root.view !== "pl" && root.view !== "lib") root.go("lib"); root.ask("playlist", songs) } }].concat(WinampLibrary.playlists.map(entry))
      if (!root.connected) return out
      var copies = !root.allSpotify(songs), theirs = (copies ? root.service.playlists : root.service.editablePlaylists()).map(entry)
      return out.concat(copies && theirs.length ? [null, { text: "Spotify playlists (into a mixed copy)", off: true }] : [null], theirs.length ? theirs : [{ text: root.service.playlistsLoading ? "Loading your playlists…" : "You have no Spotify playlist to add to", off: true }])
    }
  }
  function songMenu(song, index) {
    return function() {
      var many = root.chosen.length > 1 && root.picked[root.keyOf(song)], songs = many ? root.chosen : [song]
      var track = song.type === "track", out = [{ text: "Play", act: function() { root.playAt(index) } }]
      var spotify = WinampLibrary.sourceOf(song) === "spotify"
      var inQueue = root.view === "pl" && root.kind === "queue"
      var inLiked = root.view === "pl" && root.kind === "liked"
      if (track || song.type === "episode") {
        if (!inQueue) out.push({ text: many ? "Add " + songs.length + " songs to queue" : "Add to queue", act: function() { WinampEngine.enqueue(songs) } })
        out.push({ text: many ? "Add " + songs.length + " songs to playlist…" : "Add to playlist…", act: function() {
          var spot = root.lastSpot
          root.menuAt(spot.x, spot.y, root.playlistChoices(songs))
        } })
      }
      if (root.editable && root.view === "pl") {
        out.push(null)
        out.push({ text: many ? "Remove " + songs.length + " songs" + (inQueue ? " from queue" : " from playlist") : inQueue ? "Remove from queue" : "Remove from playlist", act: function() { root.remove(songs) } })
        if (inQueue) out.push({ text: "Clear queue", off: !WinampEngine.clearable, act: function() { root.clearQueue() } })
        out.push({ text: "Move up", off: !root.canMove(song, -1), act: function() { root.move(song, -1) } })
        out.push({ text: "Move down", off: !root.canMove(song, 1), act: function() { root.move(song, 1) } })
      } else if (inLiked) {
        out.push(null)
        out.push({ text: many ? "Remove " + songs.length + " songs from Liked Songs" : "Remove from Liked Songs", act: function() { songs.forEach(function(one) { if (WinampEngine.isLiked(one)) WinampEngine.toggleLiked(one) }) } })
      }
      out.push(null)
      if (!inLiked) out.push({ text: WinampEngine.isLiked(song) ? "Remove from Liked Songs" : "Save to Liked Songs", act: function() { WinampEngine.toggleLiked(song) } })
      if (track) out.push({ text: "Rate this song…", act: function() { root.menuAt(root.lastSpot.x, root.lastSpot.y, root.starChoices(song)) } })
      if (track && spotify && root.connected) out.push({ text: "Start radio from this song", act: function() { root.service.startRadio(song) } })
      if (track && spotify && root.connected && song.artists && song.artists.length) out.push({ text: "Go to artist", act: function() { root.openItem(song.artists[0]) } })
      if (song.albumItem) out.push({ text: "Go to album", act: function() { root.openItem(song.albumItem) } })
      root.linkChoices(out, song)
      return out
    }
  }
  function linkChoices(out, thing) {
    if (!thing.externalUrl) return
    var tube = !!thing.own || WinampLibrary.sourceOf(thing) === "youtube"
    out.push(null, { text: tube ? "Copy YouTube link" : "Copy Spotify link", act: function() {
      if (!tube) { root.panel.copyExternal(thing); return }
      Quickshell.execDetached(["wl-copy", "--", String(thing.externalUrl)])
      WinampEngine.say("YouTube link copied")
    } }, { text: tube ? "Open on YouTube" : "Open in Spotify", act: function() { root.panel.openExternal(thing) } })
  }
  function starChoices(song) {
    return function() {
      var now = WinampHistory.stars(WinampHistory.idOf(song))
      return [5, 4, 3, 2, 1, 0].map(function(count) {
        return { text: count ? "\uDB81\uDCCE".repeat(count) : "No rating", on: count === now, act: function() { WinampHistory.rate(song, count) } }
      })
    }
  }
  property var lastSpot: ({ x: 0, y: 0 })
  function openSongMenu(song, index, x, y) {
    if (!song) return
    if (!picked[keyOf(song)]) pick(index, 0)
    lastSpot = { x: x, y: y }
    menuAt(x, y, songMenu(song, index))
  }
  function openThingMenu(thing, x, y) {
    if (!thing) return
    lastSpot = { x: x, y: y }
    if (thing.own) {
      menuAt(x, y, function() {
        var out = [{ text: "Open", act: function() { root.openItem(thing) } }, { text: "Play", off: !thing.total, act: function() { root.openItem(thing, true) } }].concat(root.listChoices(thing, null))
        root.linkChoices(out, thing)
        return out
      })
      return
    }
    menuAt(x, y, function() {
      var out = [{ text: "Open", act: function() { root.openItem(thing) } }]
      if (["show", "audiobook"].indexOf(thing.type) < 0) out.push({ text: "Play", act: function() { root.panel.activateMedia(thing) } })
      if (thing.uri) out.push({ text: (root.service.savedUrisRevision, root.service.isSaved(thing)) ? "Remove from library" : "Save to library", act: function() { root.service.toggleSaved(thing) } })
      if (thing.type === "playlist" && root.service.currentUserId !== "" && !root.service.playlistOwned(thing))
        out.push({ text: "Turn into your own playlist", off: root.service.playlistActionBusy, act: function() { root.ownCopy(thing) } })
      root.linkChoices(out, thing)
      return out
    })
  }
  function ownCopy(playlist) {
    service.makePlaylistYourOwn(playlist, function(copy) { if (copy) root.openItem(copy) })
  }
  function openNowPlayingMenu(x, y) {
    var now = player ? player.currentTrackItem : null
    if (!now) return
    lastSpot = { x: x, y: y }
    menuAt(x, y, function() {
      var track = now.type === "track" || !now.type
      var spotify = WinampLibrary.sourceOf(now) === "spotify"
      var out = [{ text: "Add to playlist…", act: function() {
        var spot = root.lastSpot
        root.menuAt(spot.x, spot.y, root.playlistChoices([now]))
      } }]
      out.push({ text: WinampEngine.isLiked(now) ? "Remove from Liked Songs" : "Save to Liked Songs", act: function() { WinampEngine.toggleLiked(now) } })
      if (track) out.push({ text: "Rate this song…", act: function() { root.menuAt(root.lastSpot.x, root.lastSpot.y, root.starChoices(now)) } })
      if (track && spotify && root.connected) out.push({ text: "Start radio from this song", act: function() { root.service.startRadio(now) } })
      if (root.player && root.player.currentArtistContextAvailable) out.push({ text: "Go to artist", act: function() { root.player.currentContext("artist", function(thing) { root.openItem(thing) }) } })
      if (root.player && root.player.currentAlbumContextAvailable) out.push({ text: "Go to album", act: function() { root.player.currentContext("album", function(thing) { root.openItem(thing) }) } })
      root.linkChoices(out, now)
      return out
    })
  }
  function barMenu(which, from) {
    if (which === "add") return openMenu(from, function() {
      var picks = root.chosen, inQueue = root.view === "pl" && root.kind === "queue"
      var out = [
        { text: "Find songs to add", act: function() { root.go("find") } },
        { text: "Add picked to playlist… (" + picks.length + ")", off: !picks.length, act: function() { root.openMenu(from, root.playlistChoices(picks)) } }
      ]
      if (!inQueue) out.push({ text: "Add picked to queue (" + picks.length + ")", off: !picks.length, act: function() { WinampEngine.enqueue(picks) } })
      out.push(null,
        { text: "Add local files…", off: WinampLibrary.picking, act: function() { root.pickFiles("files") } },
        { text: "Add local folder…", off: WinampLibrary.picking, act: function() { root.pickFiles("folder") } },
        { text: "Add YouTube link…", off: !WinampLibrary.youtube, act: function() { if (root.view !== "pl") root.go("pl"); root.ask("link") } }
      )
      return out
    })
    if (which === "rem") return openMenu(from, function() {
      var picks = root.view === "pl" ? root.chosen : [], waiting = root.undoCount, out = []
      if (root.view === "pl" && root.kind === "queue") {
        out.push({ text: "Remove picked (" + picks.length + ")", off: !picks.length || !root.editable, act: function() { root.remove(picks) } })
      } else if (root.view !== "pl" || !root.editable) {
        out.push({ text: root.view !== "pl" ? "Open a playlist or queue to remove songs" : root.kind === "liked" ? "Remove picked from Liked Songs (" + picks.length + ")" : "This list cannot be changed here",
          off: root.kind !== "liked" || root.view !== "pl" || !picks.length, act: function() { picks.forEach(function(song) { if (WinampEngine.isLiked(song)) WinampEngine.toggleLiked(song) }) } })
      } else {
        out.push({ text: "Remove picked (" + picks.length + ")", off: !picks.length, act: function() { root.remove(picks) } })
      }
      // The queue can be cleared from any page.
      out.push({ text: "Clear queue (" + (WinampEngine.clearable || "empty") + ")", off: !WinampEngine.clearable, act: function() { root.clearQueue() } })
      if (waiting) out.push(null, { text: "Undo remove (" + waiting + ")", act: root.undo })
      return out
    })
    if (which === "sel") return openMenu(from, function() {
      return [["Pick all", "all"], ["Pick none", "none"], ["Pick the others", "others"]].map(function(way) {
        return { text: way[0], off: root.view !== "pl" && root.view !== "find", act: function() { root.pickAll(way[1]) } }
      })
    })
    if (which === "misc") return openMenu(from, function() {
      return [["Original order", "default"], ["Sort by title", "name"], ["Sort by artist", "artist"], ["Sort by album", "album"], ["Sort by time", "duration"], ["Newest first", "date"]].map(function(way) {
        return { text: way[0], on: root.sort === way[1] && root.view === "pl", off: root.view !== "pl", act: function() { root.sort = way[1] } }
      }).concat([null, { text: root.filtering ? "Stop filtering" : "Filter this list", off: root.view !== "pl", act: function() { root.filtering = !root.filtering; if (!root.filtering) root.filter = "" } }])
    })
    openMenu(from, function() {
      var out = [{ text: "New playlist…", act: function() { root.go("lib"); root.ask("playlist") } }], thing = root.view === "pl" ? root.item : null
      if (root.view === "pl" && root.kind === "queue") {
        out.push({ text: "Save queue as playlist…", off: !WinampEngine.wholeQueue().length, act: function() { root.ask("queue") } })
        out.push({ text: "Clear queue", off: !WinampEngine.clearable, act: function() { root.clearQueue() } })
      }
      if (root.connected) out.push({ text: "New Spotify playlist…", act: function() { root.go("lib"); root.ask("spotify") } })
      if (root.view === "pl") {
        out.push({ text: "Play this list", off: !root.list.length, act: root.playList })
        out.push({ text: "Load this list again", act: root.reload })
        if (root.connected && root.chosen.length === 1 && root.chosen[0].type === "track" && WinampLibrary.sourceOf(root.chosen[0]) === "spotify") out.push({ text: "Start radio from picked song", act: function() { root.service.startRadio(root.chosen[0]) } })
      }
      if (thing && thing.own) out = out.concat([null], root.listChoices(thing, from))
      else if (thing && thing.type === "playlist" && root.service.currentUserId !== "" && !root.service.playlistOwned(thing))
        out.push({ text: "Turn into your own playlist", off: root.service.playlistActionBusy, act: function() { root.ownCopy(thing) } })
      if (thing) root.linkChoices(out, thing)
      return out
    }, true)
  }
  function pickFiles(what) {
    var how = into("queue")
    WinampLibrary.pick(what, "", function(paths, error) {
      if (error) WinampEngine.problem(error)
      else if (paths.length) root.bring(paths, how)
    })
  }
  function reload() {
    if (kind === "local") { WinampLibrary.rescan(); loadLocal(); return }
    if (kind === "mix" && item) {
      var list = item
      if (list.mix !== "youtube") { loadMixed(); return }
      WinampEngine.say("Asking YouTube…")
      WinampLibrary.ask({ "do": "yt-again", id: list.id }, function(ok, data, error) {
        if (!ok) { WinampEngine.problem(error); return }
        WinampEngine.say(data.total + " songs in “" + data.name + "”")
        WinampLibrary.refresh()
        if (root.mixed && root.mixed.id === list.id) root.loadMixed()
      })
      return
    }
    if (kind === "queue" && WinampEngine.session || !connected && !own) return
    if (kind === "playlist" && item) service.reloadPlaylist(item)
    else if (kind === "queue") service.loadQueue()
    else if (own) WinampHistory.refresh()
    else if (kind === "detail" && item) service.openDetail(item)
    else service.loadLibrary(kind === "episodes" ? "episodes" : "tracks", false, true)
  }
  function sleepMenu(from) {
    openMenu(from, function() {
      var on = WinampEngine.sleepActive, ours = WinampEngine.session, mode = WinampEngine.sleepAfter || root.service.sleepMode
      var out = [15, 30, 60, 120].map(function(minutes) {
        return { text: minutes < 60 ? minutes + " minutes" : minutes / 60 + (minutes > 60 ? " hours" : " hour"), act: function() { WinampEngine.sleepAfter = ""; root.service.setSleepMinutes(minutes) } }
      })
      out.push({ text: "After this song", on: mode === "track", act: function() { if (ours) { root.service.cancelSleepTimer(false); WinampEngine.sleepAfter = "track" } else root.service.sleepAfterTrack() } })
      out.push({ text: "After this album or playlist", on: mode === "context", act: function() { if (ours) { root.service.cancelSleepTimer(false); WinampEngine.sleepAfter = "context" } else root.service.sleepAfterContext() } })
      if (on) out.push(null, { text: "Turn off (" + WinampEngine.sleepText().replace(/^Sleep /, "") + ")", act: function() { WinampEngine.sleepAfter = ""; root.service.cancelSleepTimer(true) } })
      return out
    }, true)
  }
  function deviceMenu(from) {
    if (!connected || WinampEngine.here) {
      openMenu(from, [{ text: "This computer", on: true, act: function() { } }, { text: connected ? "Other devices play Spotify songs only" : "Connect Spotify in SET for other devices", off: true }], true)
      return
    }
    service.loadDevices(null, undefined, true)
    openMenu(from, function() {
      var out = root.service.devices.map(function(device) {
        return { text: device.name, on: device.active === true || device.name === root.service.playbackDeviceName,
          off: device.restricted === true && !device.activationRequired, act: function() { root.service.selectDevice(device.id, true) } }
      })
      return out.length ? out : [{ text: root.service.devicesLoading ? "Looking for devices…" : "No devices found", off: true }]
    }, true)
  }
  // The LYRICS key: the window with the words and the visualizers.
  function lyrics() {
    if (Skin.winampShowStage && !Skin.winampShadeStage) Skin.setWinamp({ winampShowStage: false })
    else Skin.setWinamp({ winampShowStage: true, winampShadeStage: false })
  }
  function installLyrics() {
    if (!service || !player.lyricsAvailable) return
    if (player.requestLyrics(panel.lyricsRequestKey) !== "opening") lyricsPrompt = true
  }
  function dropLyrics() {
    if (service && !service.lyricsPluginBusy) service.cancelLyricsPlugin(panel.lyricsRequestKey)
    lyricsPrompt = false
  }

  // --- keys every window answers --------------------------------------------------
  function key(event) {
    if (!service || !panel) return false
    var ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier, alt = event.modifiers & Qt.AltModifier
    var plain = !ctrl && !shift && !alt, k = event.key
    if (k === Qt.Key_Escape) {
      if (lyricsPrompt) dropLyrics()
      else if (stageFull) stageFull = false
      else if (naming) cancelNaming()
      else if (WinampEngine.offer || WinampEngine.asking) WinampEngine.forget()
      else if (filtering) { filtering = false; filter = "" }
      else if (!goBack()) {
        if (panel.escapeCloseArmed) panel.requestClose()
        else panel.armEscapeClose()
      }
      return true
    }
    if (k === Qt.Key_Space && plain) { deck(playing ? "pause" : "play"); return true }
    if ((k === Qt.Key_V && ctrl && !alt) || (k === Qt.Key_Insert && shift && !ctrl && !alt) || k === Qt.Key_Paste) { paste(); return true }
    if (k === Qt.Key_Slash && plain || k === Qt.Key_F && ctrl && view !== "pl") { go("find"); return true }
    if (k === Qt.Key_F && ctrl) { filtering = true; return true }
    if (k === Qt.Key_Comma && ctrl) { go("set"); return true }
    if (k === Qt.Key_Left && alt) return goBack()
    if (k === Qt.Key_A && ctrl && shift) { if (player.currentArtistContextAvailable) player.currentContext("artist", function(thing) { root.openItem(thing) }); return true }
    if (k === Qt.Key_B && ctrl && shift) { if (player.currentAlbumContextAvailable) player.currentContext("album", function(thing) { root.openItem(thing) }); return true }
    if (k === Qt.Key_L && ctrl && shift) { lyrics(); return true }
    if (k === Qt.Key_H && alt && shift) { go("disc", "foryou"); return true }
    if (k === Qt.Key_Q && alt && shift) { openSongs("queue"); return true }
    if (k === Qt.Key_D && alt && shift) { go("set"); if (connected) service.loadDevices(null, undefined, true); return true }
    if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
      var all = ["pl", "lib", "disc", "find", "set"]
      go(all[(all.indexOf(view) + (k === Qt.Key_Backtab ? 4 : 1)) % 5])
      return true
    }
    if (player.playbackControllable) {
      if (k === Qt.Key_Right && ctrl) { player.next(); return true }
      if (k === Qt.Key_Left && ctrl) { player.previous(); return true }
      if (k === Qt.Key_Right && shift) { panel.seekBy(10); return true }
      if (k === Qt.Key_Left && shift) { panel.seekBy(-10); return true }
      if (k === Qt.Key_S && ctrl) { toggleShuffle(); return true }
      if (k === Qt.Key_R && ctrl) { cycleRepeat(); return true }
    }
    if (player.volumeSupported) {
      if (k === Qt.Key_Up && ctrl) { panel.adjustVolume(0.05); return true }
      if (k === Qt.Key_Down && ctrl) { panel.adjustVolume(-0.05); return true }
      if (k === Qt.Key_M && plain) { panel.toggleMute(); return true }
    }
    return false
  }
}
