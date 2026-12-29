import QtQuick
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

  // "pl" (songs), "lib", "disc", "find", "set"
  property string view: "lib"
  // "albums", "artists", "shows", "artist" in lib; "foryou" in disc
  property string sub: ""
  property var back: ({ view: "lib", sub: "" })
  // Which songs: "playlist", "liked", "queue", "detail", "episodes", or your own: "h-top", "h-recent", "h-rated"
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
    service: root.service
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
  readonly property var item: !service ? null : kind === "playlist" ? service.selectedPlaylist
    : kind === "detail" ? service.detailItem : null
  readonly property bool artist: kind === "detail" && !!item && item.type === "artist"
  readonly property bool own: kind.indexOf("h-") === 0
  Binding { target: WinampHistory; property: "watched"; value: root.active }
  readonly property var removals: panel ? panel.winampRemovals : null
  readonly property var songs: {
    if (!service) return []
    if (kind === "liked") return service.savedTracks
    if (kind === "queue") return service.queue
    if (own) return kind === "h-top" ? WinampHistory.played : kind === "h-recent" ? WinampHistory.recent : WinampHistory.rated
    if (kind === "episodes") return service.savedEpisodes
    if (kind === "detail") return artist ? service.artistSongs : service.detailItems
    var waiting = removals ? removals.waiting.length + (removals.sent ? 1 : 0) : 0
    return waiting ? service.playlistItems.filter(function(song) { return !root.removals.hides(song) }) : service.playlistItems
  }
  readonly property var list: Api.filteredSorted(songs, filter, sort)
  readonly property bool more: !!service && (kind === "liked" ? service.savedTracksNext !== ""
    : kind === "episodes" ? service.savedEpisodesNext !== "" : kind === "playlist" ? service.playlistItemsNext !== ""
    : kind === "detail" ? (artist ? service.artistSongsNext !== "" : service.detailNext !== "") : false)
  readonly property bool loading: own ? WinampHistory.loading : !!service && (kind === "liked" ? service.savedTracksLoading
    : kind === "episodes" ? service.savedEpisodesLoading : kind === "queue" ? service.queueLoading
    : kind === "playlist" ? service.playlistItemsLoading : artist ? service.artistSongsLoading : service.detailLoading)
  readonly property string likedUri: service && service.currentUserId ? "spotify:user:" + service.currentUserId + ":collection" : ""
  readonly property string uri: kind === "liked" ? likedUri : item ? String(item.uri || "") : ""
  readonly property string name: kind === "liked" ? "Liked Songs" : kind === "queue" ? "Queue"
    : kind === "episodes" ? "Saved Episodes" : kind === "h-top" ? "Top Played" : kind === "h-recent" ? "Recently Played" : kind === "h-rated" ? "Top Rated" : item ? String(item.name || "") : "Playlist"
  readonly property int count: item && !artist && item.total > songs.length ? item.total : songs.length
  readonly property bool editable: kind === "playlist" && !!item && service.playlistEditable(item)
  readonly property string empty: !service ? "Spotify is unavailable." : loading ? "Loading…"
    : filter.trim() !== "" ? "No songs match “" + filter.trim() + "”."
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
  readonly property string playingFrom: service && service.remotePlayback ? String(service.remotePlayback.contextUri || "") : ""
  readonly property string currentUri: service ? String(service.currentUri || "") : ""

  // --- picking ----------------------------------------------------------------
  function keyOf(song) { return song.uri + "#" + (Number.isInteger(song.playlistPosition) ? song.playlistPosition : "") }
  readonly property var chosen: {
    var picks = picked, from = view === "find" ? found : list
    return from.filter(function(song) { return picks[keyOf(song)] === true })
  }
  readonly property var found: service ? service.searchItems("track") : []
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
      service.loadSidebarPlaylists()
      if (part === "albums" || part === "artists" || part === "shows") service.loadLibrary(part, false)
      else service.loadLibrary("tracks", false)
    } else if (next === "disc") {
      steer(part === "foryou" ? "home" : "discover")
      if (part === "foryou") { service.loadLibrary("albums", false); service.loadLibrary("tracks", false) }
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
    if (which === "queue") { steer("queue"); if (service && !queueJumping) service.loadQueue() }
    else if (own) { steer("library"); WinampHistory.refresh() }
    else {
      if (panel) panel.libraryType = which === "episodes" ? "episodes" : "tracks"
      steer("library")
      if (service) service.loadLibrary(which === "episodes" ? "episodes" : "tracks", false)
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
    if (text.trim() === "") service.clearSearch()
    else { service.cancelSearch(false); wait.restart() }
  }
  function searchNow() { wait.stop(); searchMore(true) }
  Timer { id: wait; interval: Api.SEARCH_DEBOUNCE_MS; onTriggered: root.searchMore() }
  function searchMore(again) {
    if (!service || !panel || view !== "find" && !again) return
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
    if (queueJumping) return
    if (service && service.accountConnected && Skin.winampShowArt && !Skin.winampShadeArt) service.loadQueue(undefined, undefined, true)
  }
  onActiveChanged: if (active) { follow(); freshQueue() } else { menu = null; lyricsPrompt = false; stageFull = false }

  // --- playing ------------------------------------------------------------------
  readonly property bool playing: !!panel && panel.shownPlaying
  readonly property bool hasTrack: !!service && !!(service.title || service.lastPlayedItem)
  readonly property var idle: service ? service.lastPlayedItem : null
  readonly property string title: Api.idleMediaText(service ? service.title : "", idle, "name", "")
  readonly property string by: Api.idleMediaText(service ? service.artist : "", idle, "subtitle", "")
  readonly property string album: service ? String(service.album || idle && idle.album || "") : ""
  readonly property string art: service && service.artworkEnabled ? Api.idleMediaText(service.artUrl, idle, "imageUrl", "") : ""
  // Where the song playing stands in the open list, from 1; 0 when it is not in it.
  readonly property int position: {
    if (currentUri) for (var i = 0; i < list.length; i++) if (list[i].uri === currentUri) return i + 1
    return 0
  }
  readonly property string song: (by && title ? by + " - " : "") + title
  readonly property string length: service && service.lengthSeconds > 0 ? clock(service.lengthSeconds) : ""
  readonly property string marquee: !title ? "OMAMP"
    : (position ? position + ". " : "") + song + (length ? " (" + length + ")" : "")
  // The rolled-up playlist window. NOW PLAYING already names the song when it is open, so
  // this strip says which list and where in it; alone, it names the song as Winamp did.
  readonly property string strip: Skin.winampShowArt || !title
    ? name + " \u00b7 " + (position ? position + "/" : "") + count
    : (position ? position + ". " : "") + song
  // Good and bad news takes the title's place for a moment, as in the program.
  readonly property string note: Skin.wszNote || (service ? service.lastError || service.statusMessage : "")
  property int noteTick: 0
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onOperationFailed() { root.noteTick++ }
  }
  readonly property var upNext: {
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
    } else if (kind === "queue") {
      if (!jumpInQueue(list[index])) playSong(list[index], list, "")
    } else playSong(list[index], list, artist ? "" : uri)
  }
  function playList() {
    if (item && !artist && filter.trim() === "" && sort === "default") panel.activateMedia(item)
    else if (list.length) playAt(0)
  }
  function deck(key) {
    if (!service || !panel) return
    if (key !== "eject") cancelQueueJump()
    if (key === "prev") service.previous()
    else if (key === "next") service.next()
    else if (key === "play") { if (!playing) panel.togglePlayback() }
    else if (key === "pause") panel.togglePlayback()
    else if (key === "stop") { if (playing) panel.togglePlayback(); service.seekSeconds(0) }
    else if (key === "eject") view === "find" && Skin.winampShowPl && !Skin.winampShadePl ? go("pl") : go("find")
  }

  // --- changing playlists -------------------------------------------------------
  property var adding: []
  function addTo(items, playlist) {
    adding = adding.concat(items.map(function(song) { return { song: song, playlist: playlist } }))
    addNext()
  }
  function addNext() {
    if (!service || service.playlistActionBusy || !adding.length) return
    var job = adding[0]
    adding = adding.slice(1)
    service.addItemToPlaylist(job.song, job.playlist)
  }
  function remove(items) {
    if (!editable || !removals) return
    items.forEach(function(song) { root.removals.add(song, root.item) })
    picked = ({})
  }
  function undo() { if (panel) panel.undoRemove() }
  function create(name) {
    var value = String(name || "").trim()
    if (!value || !service || service.playlistActionBusy) return
    naming = false
    service.createPlaylist(value, function(made) { if (made) root.openItem(made) })
  }
  function move(song, way) {
    var at = service.playlistItems.indexOf(song)
    if (at >= 0) service.movePlaylistItem(at, way, item, service.playlistItems.length)
  }
  function canMove(song, way) {
    if (!editable || filter.trim() !== "" || sort !== "default" || removals && removals.waiting.length) return false
    var at = service.playlistItems.indexOf(song)
    return at >= 0 && at + way >= 0 && at + way < service.playlistItems.length
  }

  // --- menus. `from` is the key they open from -----------------------------------
  function openMenu(from, items, right) {
    var at = from.mapToItem(null, 0, 0)
    menu = { items: items, x: right ? at.x + from.width : at.x, y: at.y + from.height, up: at.y, right: right === true }
  }
  function menuAt(x, y, items) { menu = { items: items, x: x, y: y } }
  function playlistChoices(songs) {
    return function() {
      var out = root.service.editablePlaylists().map(function(playlist) {
        return { text: playlist.name, act: function() { root.addTo(songs, playlist) } }
      })
      return out.length ? out : [{ text: root.service.playlistsLoading ? "Loading your playlists…" : "You have no playlist to add to", off: true }]
    }
  }
  function songMenu(song, index) {
    var again = menu
    return function() {
      var many = root.chosen.length > 1 && root.picked[root.keyOf(song)], songs = many ? root.chosen : [song]
      var track = song.type === "track", out = [{ text: "Play", act: function() { root.playAt(index) } }]
      if (track) out.push({ text: "Start radio from this song", act: function() { root.service.startRadio(song) } })
      if (track || song.type === "episode") {
        out.push({ text: many ? "Add " + songs.length + " songs to queue" : "Add to queue", act: function() { songs.forEach(function(one) { root.service.addToQueue(one) }) } })
        out.push({ text: many ? "Add " + songs.length + " songs to playlist…" : "Add to playlist…", act: function() {
          var spot = root.lastSpot
          root.menuAt(spot.x, spot.y, root.playlistChoices(songs))
        } })
      }
      if (track) out.push({ text: "Rate this song…", act: function() { root.menuAt(root.lastSpot.x, root.lastSpot.y, root.starChoices(song)) } })
      out.push(null)
      if (track && song.artists && song.artists.length) out.push({ text: "Go to artist", act: function() { root.openItem(song.artists[0]) } })
      if (song.albumItem) out.push({ text: "Go to album", act: function() { root.openItem(song.albumItem) } })
      out.push({ text: (root.service.savedUrisRevision, root.service.isSaved(song)) ? "Remove from Liked Songs" : "Save to Liked Songs", act: function() { root.service.toggleSaved(song) } })
      if (root.editable && root.view === "pl") {
        out.push(null)
        out.push({ text: "Move up", off: !root.canMove(song, -1), act: function() { root.move(song, -1) } })
        out.push({ text: "Move down", off: !root.canMove(song, 1), act: function() { root.move(song, 1) } })
        out.push({ text: many ? "Remove " + songs.length + " songs" : "Remove from playlist", act: function() { root.remove(songs) } })
      }
      if (song.externalUrl) out.push(null, { text: "Copy Spotify link", act: function() { root.panel.copyExternal(song) } },
        { text: "Open in Spotify", act: function() { root.panel.openExternal(song) } })
      return out
    }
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
    menuAt(x, y, function() {
      var out = [{ text: "Open", act: function() { root.openItem(thing) } }]
      if (["show", "audiobook"].indexOf(thing.type) < 0) out.push({ text: "Play", act: function() { root.panel.activateMedia(thing) } })
      if (thing.uri) out.push({ text: (root.service.savedUrisRevision, root.service.isSaved(thing)) ? "Remove from library" : "Save to library", act: function() { root.service.toggleSaved(thing) } })
      if (thing.type === "playlist" && root.service.currentUserId !== "" && !root.service.playlistOwned(thing))
        out.push({ text: "Turn into your own playlist", off: root.service.playlistActionBusy, act: function() { root.ownCopy(thing) } })
      if (thing.externalUrl) out.push(null, { text: "Copy Spotify link", act: function() { root.panel.copyExternal(thing) } },
        { text: "Open in Spotify", act: function() { root.panel.openExternal(thing) } })
      return out
    })
  }
  function ownCopy(playlist) {
    service.makePlaylistYourOwn(playlist, function(copy) { if (copy) root.openItem(copy) })
  }
  function barMenu(which, from) {
    if (which === "add") return openMenu(from, function() {
      var picks = root.chosen, now = root.service.currentTrackItem
      return [
        { text: "Find songs to add", act: function() { root.go("find") } },
        { text: root.editable ? "Add the song playing now here" : "Add the song playing now…", off: !now, act: function() {
          if (root.editable) root.addTo([now], root.item)
          else root.openMenu(from, root.playlistChoices([now]))
        } },
        { text: "Add picked to playlist… (" + picks.length + ")", off: !picks.length, act: function() { root.openMenu(from, root.playlistChoices(picks)) } },
        { text: "Add picked to queue (" + picks.length + ")", off: !picks.length, act: function() { picks.forEach(function(song) { root.service.addToQueue(song) }) } }
      ]
    })
    if (which === "rem") return openMenu(from, function() {
      var picks = root.view === "pl" ? root.chosen : [], waiting = root.removals ? root.removals.count : 0, out = []
      if (root.view !== "pl" || !root.editable)
        out.push({ text: root.view !== "pl" ? "Open a playlist to remove songs" : root.kind === "liked" ? "Take picked out of Liked Songs (" + picks.length + ")" : "This list cannot be changed here",
          off: root.kind !== "liked" || root.view !== "pl" || !picks.length, act: function() { picks.forEach(function(song) { if (root.service.isSaved(song)) root.service.toggleSaved(song) }) } })
      else out.push({ text: "Remove picked (" + picks.length + ")", off: !picks.length, act: function() { root.remove(picks) } })
      if (waiting) out.push({ text: "Undo remove (" + waiting + ")", act: root.undo })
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
      var out = [{ text: "New playlist…", act: function() { root.go("lib"); root.naming = true } }], thing = root.view === "pl" ? root.item : null
      if (root.view === "pl") {
        out.push({ text: "Play this list", off: !root.list.length, act: root.playList })
        out.push({ text: "Load this list again", act: root.reload })
        if (root.chosen.length === 1 && root.chosen[0].type === "track") out.push({ text: "Start radio from picked song", act: function() { root.service.startRadio(root.chosen[0]) } })
      }
      if (thing && thing.type === "playlist" && root.service.currentUserId !== "" && !root.service.playlistOwned(thing))
        out.push({ text: "Turn into your own playlist", off: root.service.playlistActionBusy, act: function() { root.ownCopy(thing) } })
      if (thing && thing.externalUrl) out.push(null, { text: "Copy Spotify link", act: function() { root.panel.copyExternal(thing) } },
        { text: "Open in Spotify", act: function() { root.panel.openExternal(thing) } })
      return out
    }, true)
  }
  function reload() {
    if (kind === "playlist" && item) service.reloadPlaylist(item)
    else if (kind === "queue") service.loadQueue()
    else if (own) WinampHistory.refresh()
    else if (kind === "detail" && item) service.openDetail(item)
    else service.loadLibrary(kind === "episodes" ? "episodes" : "tracks", false, true)
  }
  function sleepMenu(from) {
    openMenu(from, function() {
      var on = root.service.sleepActive, mode = root.service.sleepMode
      var out = [15, 30, 60, 120].map(function(minutes) {
        return { text: minutes < 60 ? minutes + " minutes" : minutes / 60 + (minutes > 60 ? " hours" : " hour"), act: function() { root.service.setSleepMinutes(minutes) } }
      })
      out.push({ text: "After this song", on: mode === "track", act: function() { root.service.sleepAfterTrack() } })
      out.push({ text: "After this album or playlist", on: mode === "context", act: function() { root.service.sleepAfterContext() } })
      if (on) out.push(null, { text: "Turn off (" + root.service.sleepStatusText().replace(/^Sleep /, "") + ")", act: function() { root.service.cancelSleepTimer(true) } })
      return out
    }, true)
  }
  function deviceMenu(from) {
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
    if (!service || !service.lyricsAvailable) return
    if (service.requestLyrics(panel.lyricsRequestKey) !== "opening") lyricsPrompt = true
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
      else if (naming) naming = false
      else if (filtering) { filtering = false; filter = "" }
      else if (!goBack()) {
        if (panel.escapeCloseArmed) panel.requestClose()
        else panel.armEscapeClose()
      }
      return true
    }
    if (k === Qt.Key_Space && plain) { if (service.playbackStartable) panel.togglePlayback(); return true }
    if (k === Qt.Key_Slash && plain || k === Qt.Key_F && ctrl && view !== "pl") { go("find"); return true }
    if (k === Qt.Key_F && ctrl) { filtering = true; return true }
    if (k === Qt.Key_Comma && ctrl) { go("set"); return true }
    if (k === Qt.Key_Left && alt) return goBack()
    if (k === Qt.Key_A && ctrl && shift) { if (service.currentArtistContextAvailable) service.currentContext("artist", function(thing) { root.openItem(thing) }); return true }
    if (k === Qt.Key_B && ctrl && shift) { if (service.currentAlbumContextAvailable) service.currentContext("album", function(thing) { root.openItem(thing) }); return true }
    if (k === Qt.Key_L && ctrl && shift) { lyrics(); return true }
    if (k === Qt.Key_H && alt && shift) { go("disc", "foryou"); return true }
    if (k === Qt.Key_Q && alt && shift) { openSongs("queue"); return true }
    if (k === Qt.Key_D && alt && shift) { go("set"); service.loadDevices(null, undefined, true); return true }
    if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
      var all = ["pl", "lib", "disc", "find", "set"]
      go(all[(all.indexOf(view) + (k === Qt.Key_Backtab ? 4 : 1)) % 5])
      return true
    }
    if (service.playbackControllable) {
      if (k === Qt.Key_Right && ctrl) { service.next(); return true }
      if (k === Qt.Key_Left && ctrl) { service.previous(); return true }
      if (k === Qt.Key_Right && shift) { panel.seekBy(10); return true }
      if (k === Qt.Key_Left && shift) { panel.seekBy(-10); return true }
      if (k === Qt.Key_S && ctrl) { toggleShuffle(); return true }
      if (k === Qt.Key_R && ctrl) { cycleRepeat(); return true }
    }
    if (service.volumeSupported) {
      if (k === Qt.Key_Up && ctrl) { panel.adjustVolume(0.05); return true }
      if (k === Qt.Key_Down && ctrl) { panel.adjustVolume(-0.05); return true }
      if (k === Qt.Key_M && plain) { panel.toggleMute(); return true }
    }
    return false
  }
}
