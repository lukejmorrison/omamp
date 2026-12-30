import QtQuick
import "."
import ".."

// The one lower window: the playlist window of the skin with five places in it. PL is the
// open list of songs, LIB the library, DISC the shelves, FIND the search, SET the settings.
// The bottom bar is the skin's own picture and its keys work.
WinampFrame {
  id: root
  property var model: null
  readonly property var service: model ? model.service : null
  readonly property var panel: model ? model.panel : null
  readonly property string view: model ? model.view : "pl"
  readonly property string sub: model ? model.sub : ""
  bar: !shaded
  shaded: Skin.winampShadePl
  title: "pl-title"
  strip: model ? model.strip : ""
  stripRight: model ? model.length : ""

  readonly property real room: width - 2 * rail
  readonly property real gap: Skin.wpx(8)
  readonly property real shelf: room - 2 * gap
  // Covers in a row: side by side with their words while the window is narrow.
  readonly property int columns: Math.max(2, Math.min(6, Math.floor((shelf + gap) / (90 * unit))))
  readonly property bool sideways: columns === 2 && unit >= 1.7
  readonly property int listColumns: shelf >= Skin.wpx(640) ? 2 : 1
  readonly property real tile: Math.floor((shelf - gap * (columns - 1)) / columns * Skin.dpr) / Skin.dpr
  readonly property bool pictures: !!service && service.artworkEnabled
  readonly property bool typing: search.input.activeFocus || filterField.input.activeFocus || nameField.input.activeFocus
    || (settings.item ? settings.item.typing : false)

  function letGo() { list.forceActiveFocus() }
  // The line that asks for a name; a press anywhere else takes the question back (WinampAway).
  readonly property alias nameZone: nameLine
  // Where a song comes from, where a list has more than one kind.
  readonly property var signs: ({ spotify: "\uf1bc", local: "\uDB80\uDE4B", youtube: "\uDB81\uDDC3" })

  // The signs come from different fonts with different edges; each is set by the middle of its ink.
  component Ink: TextMetrics { font.family: Skin.family; font.pixelSize: Skin.wfont(12) }
  Ink { id: inkSpotify; text: root.signs.spotify }
  Ink { id: inkLocal; text: root.signs.local }
  Ink { id: inkYoutube; text: root.signs.youtube }
  function inkMiddle(source) {
    var one = source === "spotify" ? inkSpotify : source === "local" ? inkLocal : inkYoutube
    return one.tightBoundingRect.x + one.tightBoundingRect.width / 2
  }

  // --- what stands in the list, from top to bottom ----------------------------
  function pairs(out, items) {
    for (var i = 0; i < items.length; i += listColumns) out.push({ kind: "nav", items: items.slice(i, i + listColumns) })
  }
  function shelfOf(out, id, text, items, all) {
    if (!items || !items.length) return
    var usual = columns === 2 ? 4 : columns, open = all || model.opened === id
    out.push({ kind: "shelf", text: text, id: id, more: !all && items.length > usual, open: open })
    var shown = open ? items : items.slice(0, usual)
    for (var i = 0; i < shown.length; i += columns) out.push({ kind: "cards", items: shown.slice(i, i + columns) })
  }
  function songsOf(out, items, from) { for (var i = 0; i < items.length; i++) out.push({ kind: "song", item: items[i], at: (from || 0) + i }) }
  // The queue: what you put in yourself, then what the list goes on with.
  function queueOf(out, items) {
    var mine = 0
    while (mine < items.length && items[mine].byHand === true) mine++
    if (mine) out.push({ kind: "head", text: "Queued by you", note: String(mine) })
    songsOf(out, items.slice(0, mine))
    if (mine && mine < items.length) out.push({ kind: "head", text: "Then", note: String(items.length - mine) })
    songsOf(out, items.slice(mine), mine)
  }
  // One source's part of what a search found; `from` is where it starts in all of it.
  function foundOf(out, id, text, items, from, all, more) {
    if (!items.length) return
    var few = model.opened === id ? items.length : all
    out.push({ kind: "head", text: text, note: more || id === "local" && items.length >= 60 ? items.length + "+" : String(items.length) })
    songsOf(out, items.slice(0, few), from)
    if (items.length > few) out.push({ kind: "more", text: "All songs found", act: function() { root.model.opened = id } })
    else if (model.opened === id && more) out.push({ kind: "more", text: service.searchLoading ? "Loading…" : "More songs", act: more })
  }
  readonly property var rows: {
    var out = [], m = model, s = service
    if (!m || !s || shaded) return out
    if (view === "pl") {
      if (m.kind === "queue" && m.filter.trim() === "" && m.sort === "default") queueOf(out, m.list)
      else songsOf(out, m.list)
      if (!m.list.length) out.push({ kind: "note", text: m.empty })
      else if (m.loading) out.push({ kind: "note", text: "Loading…" })
    } else if (view === "lib") {
      if (sub === "albums" || sub === "artists" || sub === "shows") {
        var kept = s.libraryItems(sub)
        shelfOf(out, "all", "", kept, true)
        if (!kept.length) out.push({ kind: "note", text: s.libraryLoading(sub) ? "Loading…" : "Nothing saved here yet." })
      } else if (sub === "artist") {
        if (s.artistSongs.length) out.push({ kind: "head", text: "Songs" })
        songsOf(out, m.kind === "detail" ? m.list : [])
        if (s.artistSongsNext !== "") out.push({ kind: "more", text: s.artistSongsLoading ? "Loading…" : "More songs", act: s.loadMoreArtistSongs })
        shelfOf(out, "a-albums", "Albums", s.artistAlbums, false)
        shelfOf(out, "a-lists", "Playlists", (s.artistThisIsPlaylist ? [s.artistThisIsPlaylist] : []).concat(s.artistPlaylists), false)
        if (!out.length) out.push({ kind: "note", text: s.artistCatalogLoading || s.detailLoading ? "Loading…" : "Nothing found for this artist." })
      } else {
        out.push({ kind: "head", text: "Library" })
        var liked = WinampLibrary.likes.length + (m.connected && s.savedTracksLoaded ? s.savedTracks.length : 0), session = WinampEngine.session
        var places = [
          { icon: "\uDB80\uDED1", text: "Liked Songs", note: liked || s.savedTracksLoaded ? liked + (s.savedTracksNext ? "+" : "") : "", uri: "liked", act: function() { m.openSongs("liked") } },
          { icon: "\uDB81\uDF5A", text: "Local Music", note: WinampLibrary.count ? String(WinampLibrary.count) : "", uri: "local", act: function() { m.openSongs("local") } },
          { icon: "\ue905", text: "Queue", note: session ? String(WinampEngine.upcomingCount) : m.connected && s.queueLoaded ? String(s.queue.length) : "", uri: "queue", act: function() { m.openSongs("queue") } },
        ]
        if (m.connected) places = places.concat([
          { icon: "\uDB80\uDC25", text: "Albums", note: s.savedAlbumsLoaded ? s.savedAlbums.length + (s.savedAlbumsNext ? "+" : "") : "", act: function() { m.go("lib", "albums") } },
          { icon: "\ue906", text: "For You", note: "", act: function() { m.go("disc", "foryou") } },
          { icon: "\uDB80\uDC04", text: "Artists", note: "", act: function() { m.go("lib", "artists") } },
          { icon: "\uDB82\uDC03", text: "Podcasts", note: "", act: function() { m.go("lib", "shows") } },
          { icon: "\uDB81\uDC0A", text: "Saved Episodes", note: "", uri: "episodes", act: function() { m.openSongs("episodes") } }
        ])
        if (m.connected && s.lastRadioPlaylist) places.splice(3, 0, { icon: "\ue904", text: s.lastRadioPlaying ? "Radio playing now" : "Last Radio", note: "", item: s.lastRadioPlaylist })
        pairs(out, places)
        if (!m.connected) out.push({ kind: "more", text: "Connect Spotify in SET", act: function() { m.go("set") } })
        out.push({ kind: "head", text: "Your listening" })
        pairs(out, [
          { icon: "\uDB80\uDE38", text: "Top Played", note: WinampHistory.played.length ? String(WinampHistory.played.length) : "", uri: "h-top", act: function() { m.openSongs("h-top") } },
          { icon: "\uDB80\uDEDA", text: "Recently Played", note: WinampHistory.recent.length ? String(WinampHistory.recent.length) : "", uri: "h-recent", act: function() { m.openSongs("h-recent") } },
          { icon: "\uDB81\uDCCE", text: "Top Rated", note: WinampHistory.rated.length ? String(WinampHistory.rated.length) : "", uri: "h-rated", act: function() { m.openSongs("h-rated") } }
        ])
        // Your own first, then Spotify's.
        var mine = WinampLibrary.playlists, theirs = m.connected ? s.playlists : [], lists = mine.concat(theirs)
        out.push({ kind: "head", text: "Playlists", note: lists.length ? lists.length + (theirs.length && s.playlistsNext ? "+" : "") : "", create: true })
        pairs(out, lists.map(function(p) { return { text: p.name, note: (p.mix === "youtube" ? root.signs.youtube + "  " : "") + (p.total ? p.total : p.own ? "empty" : ""), item: p } }))
        if (!lists.length) out.push({ kind: "note", text: m.connected && s.playlistsLoading ? "Loading your playlists…" : "No playlists yet. NEW makes one that takes songs from anywhere." })
      }
    } else if (view === "disc" && !m.connected) {
      out.push({ kind: "note", text: "Discover comes from Spotify. Connect it in SET." })
    } else if (view === "disc") {
      if (sub === "foryou") {
        shelfOf(out, "recent", "Recently played", s.recentTracks, false)
        shelfOf(out, "top", "Your top songs", s.topTracks, false)
        shelfOf(out, "tops", "Your top artists", s.topArtists, false)
        shelfOf(out, "yours", "Your playlists", s.playlists, false)
        shelfOf(out, "kept", "Your albums", s.savedAlbums, false)
        var seen = ({}), from = []
        s.savedTracks.forEach(function(t) { if (t.albumItem && t.albumItem.id && !seen[t.albumItem.id]) { seen[t.albumItem.id] = 1; from.push(t.albumItem) } })
        shelfOf(out, "liked", "Albums with songs you liked", from, false)
        if (!out.length) out.push({ kind: "note", text: s.playlistsLoading || s.homeLoading ? "Loading…" : "Save some songs and albums, and they turn up here." })
      } else {
        var made = [], fresh = [], rest = []
        s.discoverPlaylists.forEach(function(p) {
          if (/^(discover weekly|release radar|daylist|daily mix)/i.test(p.name)) made.push(p)
          else if (/(new music|fresh finds)/i.test(p.name)) fresh.push(p)
          else rest.push(p)
        })
        shelfOf(out, "made", "Mixes for you", made, false)
        shelfOf(out, "new", "New music", fresh, false)
        shelfOf(out, "rest", "More to explore", rest, false)
        if (!out.length) out.push({ kind: "note", text: s.discoverLoading ? "Finding playlists…" : s.discoverMessage || "No playlists to discover yet." })
      }
    } else if (view === "find") {
      var term = m.query.trim()
      if (term === "") out.push({ kind: "note", text: m.connected ? "Type a song, artist, album or playlist." : "Type a song or an artist, or paste a YouTube link." })
      else {
        var one = m.findSource !== "all", spotify = m.connected && m.wants("spotify") && !WinampLibrary.link(term)
        foundOf(out, "local", "On this computer", m.foundHere, 0, one ? 60 : 5, null)
        foundOf(out, "songs", m.foundHere.length || m.foundOnYouTube.length ? "Spotify" : "Songs", m.foundOnSpotify, m.foundHere.length, 8, spotify && s.searchNext("track") ? function() { s.loadMoreSearch("track") } : null)
        foundOf(out, "tube", "YouTube", m.foundOnYouTube, m.foundHere.length + m.foundOnSpotify.length, one ? 12 : 5, null)
        if (spotify) {
          shelfOf(out, "f-albums", "Albums", s.searchItems("album"), false)
          shelfOf(out, "f-lists", "Playlists", s.searchItems("playlist"), false)
          shelfOf(out, "f-artists", "Artists", s.searchItems("artist"), false)
        }
        if (m.wants("youtube") && m.tubeLoading) out.push({ kind: "note", text: "Asking YouTube…" })
        else if (m.wants("youtube") && m.tubeError) out.push({ kind: "note", text: "YouTube: " + m.tubeError })
        if (spotify && s.searchError) out.push({ kind: "note", text: s.searchError })
        else if (spotify && (s.searchLoading || s.searchQuery !== term && !out.length)) out.push({ kind: "note", text: "Searching…" })
        else if (!out.length && !WinampEngine.offer) out.push({ kind: "note", text: "Nothing found for \u201c" + term + "\u201d." })
      }
    }
    return out
  }
  function highOf(row) {
    if (!row) return 0
    if (row.kind === "song") return Skin.wpx(20)
    if (row.kind === "nav") return Skin.wpx(24)
    if (row.kind === "head") return Skin.wpx(32)
    if (row.kind === "shelf") return row.text ? Skin.wpx(32) : Skin.wpx(4)
    if (row.kind === "more") return Skin.wpx(28)
    if (row.kind === "cards") return sideways ? (pictures ? Math.round(46 * unit * Skin.dpr) / Skin.dpr : Skin.wpx(40)) + gap : (pictures ? tile : 0) + Skin.wpx(20 + 16 + 4) + gap
    return Skin.wpx(72)
  }

  // The list keeps its place while songs are added, so its rows are only counted here.
  ListModel { id: slots }
  function count() {
    while (slots.count > rows.length) slots.remove(rows.length, slots.count - rows.length)
    if (slots.count < rows.length) {
      var more = []
      for (var i = slots.count; i < rows.length; i++) more.push({ n: 0 })
      slots.append(more)
    }
    settle.restart()
  }
  onRowsChanged: count()
  property string here: ""
  readonly property string place: model ? model.place : ""
  onPlaceChanged: {
    if (model) model.tops[here] = list.contentY
    here = place
    list.wanted = model && model.tops[place] || 0
    cursor = -1
    settle.restart()
  }
  Component.onCompleted: { here = place; list.wanted = model && model.tops[place] || 0; count() }
  Component.onDestruction: if (model) model.tops[here] = list.contentY
  Timer { id: settle; interval: 0; onTriggered: list.come() }

  // --- the keyboard's own place: everything that can be opened, in order -------
  property int cursor: -1
  readonly property var targets: {
    var out = []
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (row.kind === "song" || row.kind === "more") out.push({ row: i, col: 0 })
      else if (row.items) for (var c = 0; c < row.items.length; c++) out.push({ row: i, col: c })
    }
    return out
  }
  readonly property var target: cursor >= 0 && cursor < targets.length ? targets[cursor] : null
  function under(row, col) { return !!target && target.row === row && target.col === col }
  function put(row, col) { for (var i = 0; i < targets.length; i++) if (targets[i].row === row && targets[i].col === col) { cursor = i; return } }
  function step(by, rowwise, event) {
    if (!targets.length) return
    var at = target
    if (!at) {
      // Start from the song that is picked or playing.
      var from = view === "pl" ? model.list.findIndex(function(song) { return model.picked[model.keyOf(song)] === true }) : -1
      if (from < 0 && view === "pl") from = model.position - 1
      cursor = Math.max(0, from)
    } else if (rowwise) {
      var i = cursor
      while (i + by >= 0 && i + by < targets.length && targets[i].row === at.row) i += by
      if (targets[i].row !== at.row) {
        var row = targets[i].row, best = i
        for (var j = i; j >= 0 && j < targets.length && targets[j].row === row; j += by)
          if (Math.abs(targets[j].col - at.col) <= Math.abs(targets[best].col - at.col)) best = j
        cursor = best
      }
    } else cursor = Math.max(0, Math.min(targets.length - 1, cursor + by))
    reveal(event)
  }
  function reveal(event) {
    var row = rows[target.row]
    if (row.kind === "song") model.pick(row.at, event ? event.modifiers & Qt.ShiftModifier : 0)
    list.positionViewAtIndex(target.row, ListView.Contain)
    list.snap(list.contentY)
  }
  function open(row, col) {
    if (row.kind === "song") model.playAt(row.at)
    else if (row.act) row.act()
    else if (row.items) {
      var thing = row.items[col]
      if (thing.act) thing.act()
      else model.openItem(thing.item || thing)
    }
  }
  function key(event) {
    if (!model || shaded || view === "set") return false
    var k = event.key, ctrl = event.modifiers & Qt.ControlModifier
    if (k === Qt.Key_Down && !ctrl) step(1, true, event)
    else if (k === Qt.Key_Up && !ctrl) step(-1, true, event)
    else if (typing) return false
    else if (k === Qt.Key_Right && !event.modifiers) step(1, false, event)
    else if (k === Qt.Key_Left && !event.modifiers) step(-1, false, event)
    else if (k === Qt.Key_PageDown) list.page(1)
    else if (k === Qt.Key_PageUp) list.page(-1)
    else if (k === Qt.Key_Home) { cursor = 0; if (target) reveal(event); list.snap(0) }
    else if (k === Qt.Key_End) { cursor = targets.length - 1; if (target) reveal(event) }
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (target) open(rows[target.row], target.col) }
    else if (k === Qt.Key_A && ctrl) model.pickAll("all")
    else if ((k === Qt.Key_Delete || k === Qt.Key_Backspace) && view === "pl") model.remove(model.chosen)
    else if (k === Qt.Key_Z && ctrl) model.undo()
    else if (k === Qt.Key_C && !event.modifiers || k === Qt.Key_Menu) {
      if (!target) return true
      var row = rows[target.row], spot = list.itemAtIndex(target.row)
      var at = spot ? spot.mapToItem(null, Skin.wpx(40), spot.height) : root.mapToItem(null, root.rail, root.head)
      if (row.kind === "song") model.openSongMenu(row.item, row.at, at.x, at.y)
      else if (row.items && (row.items[target.col].item || !row.items[target.col].act)) model.openThingMenu(row.items[target.col].item || row.items[target.col], at.x, at.y)
    } else return false
    return true
  }

  // A timer goes away with its window; a late call would find the fields gone.
  Timer {
    id: soon
    property var act: null
    function run(next) { act = next; restart() }
    interval: 0
    onTriggered: act()
  }
  Connections {
    target: root.model
    ignoreUnknownSignals: true
    function onSearchWanted() { soon.run(function() { if (root.view === "find" && !root.shaded) search.take() }) }
    function onFilteringChanged() { soon.run(function() { root.model.filtering ? filterField.take() : root.letGo() }) }
    function onNamingChanged() { if (root.model.naming) nameField.text = ""; soon.run(function() { root.model.naming ? nameField.take() : root.letGo() }) }
    function onShown() { if (root.view !== "find") soon.run(root.letGo) }
  }

  // Songs that were just queued come into sight.
  Connections {
    target: WinampEngine
    // Another order: from the top.
    function onShuffleChanged() { if (root.view === "pl" && root.model && root.model.kind === "queue") { list.wanted = 0; soon.run(function() { list.snap(list.originY) }) } }
    function onQueuedNow(key) {
      soon.run(function() {
        if (root.view !== "pl" || root.shaded || !root.model || root.model.kind !== "queue") return
        var at = root.rows.findIndex(function(row) { return row.kind === "song" && row.item.entryKey === key })
        if (at < 0) return
        list.wanted = 0
        // With the line above them, when that is what stands there.
        list.positionViewAtIndex(at, ListView.Contain)
        if (root.rows[at - 1] && root.rows[at - 1].kind === "head") list.positionViewAtIndex(at - 1, ListView.Contain)
        list.snap(list.contentY)
      })
    }
  }

  component Trim: Item {
    height: root.px(7)
    clip: true
    WinampArt {
      art: "trim"
      width: Math.ceil(parent.width / root.unit)
      height: implicitHeight
      scale: root.unit
      transformOrigin: Item.TopLeft
      fillMode: Image.TileHorizontally
      horizontalAlignment: Image.AlignLeft
    }
  }

  Item {
    id: inside
    visible: !root.shaded
    x: root.rail
    y: root.head
    width: root.room
    height: root.height - root.head - root.foot

    Row {
      id: tabs
      spacing: root.px(1)
      Repeater {
        model: [["pl", "PL", "Songs"], ["lib", "LIB", "Library and playlists"], ["disc", "DISC", "Discover and For You"], ["find", "FIND", "Search"], ["set", "SET", "Settings and skins"]]
        WinampKey {
          required property var modelData
          width: Math.floor(Math.min(60 * root.unit, (root.room - 4 * tabs.spacing) / 5) * Skin.dpr) / Skin.dpr
          unit: root.unit
          toggle: true
          label: modelData[1]
          hint: modelData[2]
          lit: root.view === modelData[0]
          onClicked: root.model.go(modelData[0])
        }
      }
    }
    Trim { x: tabs.width + root.px(1); width: Math.max(0, parent.width - x); y: root.px(5) }

    // One line under the tabs: where you are, the way back, and what fits the place.
    Item {
      id: head
      y: tabs.height
      width: parent.width
      height: Skin.wpx(root.view === "find" ? 64 : 32)
      visible: root.view !== "set" && (root.view !== "lib" || root.sub !== "" || root.model.naming)
      readonly property bool songs: root.view === "pl"
      readonly property bool deep: songs || root.view === "lib" && root.sub !== ""

      WinampField {
        id: search
        visible: root.view === "find"
        x: root.gap
        y: Skin.wpx(6)
        width: parent.width - 2 * root.gap
        height: Skin.wpx(30)
        unit: root.unit
        icon: "\uDB80\uDF49"
        hint: "Song, artist, album or playlist"
        text: root.model ? root.model.query : ""
        onEdited: function(text) { root.model.search(text) }
        onAccepted: { root.model.searchNow(); root.letGo() }
      }
      Row {
        visible: search.visible
        x: root.gap
        y: Skin.wpx(38)
        height: Skin.wpx(24)
        spacing: Skin.wpx(14)
        Repeater {
          model: root.model ? root.model.findSources : []
          WinampLine {
            required property var modelData
            height: parent.height
            size: 12
            font.bold: true
            text: modelData[1]
            color: from.containsMouse ? Skin.worn.accent : root.model.findSource === modelData[0] ? Skin.worn.gold || Skin.worn.accent : Skin.worn.dim
            MouseArea { id: from; anchors.fill: parent; anchors.margins: -Skin.wpx(3); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Search " + parent.modelData[1]; onClicked: root.model.lookIn(parent.modelData[0]) }
          }
        }
      }
      Item { id: nameLine; anchors.fill: parent; visible: nameField.visible }
      WinampField {
        id: nameField
        visible: !!root.model && root.model.naming
        x: root.gap
        y: Skin.wpx(2)
        width: make.x - x - root.gap
        height: Skin.wpx(28)
        unit: root.unit
        maximumLength: root.model && root.model.namingWhat === "link" ? 2000 : 100
        hint: root.model ? root.model.namingHint : ""
        onAccepted: root.model.create(text)
      }
      WinampKey {
        id: undoName
        visible: nameField.visible
        x: parent.width - width - root.gap
        y: Skin.wpx(2)
        width: height
        height: Skin.wpx(28)
        unit: root.unit
        icon: "\u00d7"
        hint: "Cancel"
        onClicked: root.model.cancelNaming()
      }
      WinampKey {
        id: make
        visible: nameField.visible
        x: undoName.x - width - Skin.wpx(4)
        y: Skin.wpx(2)
        height: Skin.wpx(28)
        unit: root.unit
        label: !root.model ? "" : root.model.namingWhat === "link" ? "ADD" : root.model.namingWhat === "queue" ? "SAVE" : "CREATE"
        enabled: nameField.text.trim() !== "" && !!root.service && !(root.model.namingWhat === "spotify" && root.service.playlistActionBusy)
        onClicked: root.model.create(nameField.text)
      }
      WinampKey {
        id: backKey
        visible: head.deep && !nameField.visible
        x: Skin.wpx(4)
        y: Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr
        height: root.px(12)
        width: Math.max(root.px(26), Math.ceil(implicitWidth))
        unit: root.unit
        back: true
        label: head.songs && root.model ? ({ lib: "LIB", disc: "DISC", find: "FIND", set: "SET" })[root.model.back.view] || "LIB" : "LIB"
        hint: "Back"
        onClicked: root.model.goBack()
      }
      WinampLine {
        visible: head.deep && !nameField.visible && !filterField.visible
        x: backKey.x + backKey.width + root.gap
        width: extras.x - x - root.gap
        height: parent.height
        font.bold: true
        color: Skin.worn.gold || Skin.worn.accent
        text: !root.model ? "" : head.songs ? root.model.name
          : root.sub === "artist" ? root.model.name : ({ albums: "Albums", artists: "Artists", shows: "Podcasts" })[root.sub] || ""
      }
      WinampField {
        id: filterField
        visible: head.songs && !!root.model && root.model.filtering && !nameField.visible
        x: backKey.x + backKey.width + root.gap
        y: Skin.wpx(2)
        width: extras.x - x - root.gap
        height: Skin.wpx(28)
        unit: root.unit
        icon: "\uDB80\uDF49"
        hint: "Filter this list"
        text: root.model ? root.model.filter : ""
        onEdited: function(text) { root.model.filter = text }
        onAccepted: root.letGo()
      }
      Row {
        id: extras
        visible: head.deep && !nameField.visible
        x: parent.width - width - root.gap
        height: parent.height
        spacing: Skin.wpx(6)
        WinampKey {
          visible: head.songs && !!root.model && root.model.undoCount > 0
          anchors.verticalCenter: parent.verticalCenter
          height: root.px(12)
          unit: root.unit
          label: "UNDO"
          onClicked: root.model.undo()
        }
        WinampLine {
          visible: head.songs && !(root.model && root.model.filtering)
          height: parent.height
          size: 12
          color: Skin.worn.dim
          text: !root.model ? "" : root.model.count + (root.model.count === root.model.songs.length && root.model.more ? "+" : "") + (root.model.count === 1 ? " song" : " songs")
        }
        WinampLine {
          id: filterSign
          visible: head.songs
          height: parent.height
          size: 16
          color: filterArea.containsMouse || root.model && root.model.filtering ? Skin.worn.accent : Skin.worn.dim
          text: "\uDB80\uDF49"
          MouseArea {
            id: filterArea
            anchors.fill: parent
            anchors.margins: -Skin.wpx(3)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: "Filter this list"
            onClicked: { root.model.filtering = !root.model.filtering; if (!root.model.filtering) root.model.filter = "" }
          }
        }
      }
      Row {
        visible: root.view === "disc" && !nameField.visible
        x: root.gap
        height: parent.height
        spacing: Skin.wpx(16)
        Repeater {
          model: [["", "Discover"], ["foryou", "For You"]]
          WinampLine {
            required property var modelData
            height: parent.height
            font.bold: true
            text: modelData[1]
            color: part.containsMouse ? Skin.worn.accent : root.sub === modelData[0] ? Skin.worn.gold || Skin.worn.accent : Skin.worn.dim
            MouseArea { id: part; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.model.go("disc", parent.modelData[0]) }
          }
        }
      }
    }

    // A YouTube link is being looked at.
    Item {
      id: checking
      visible: WinampEngine.asking && root.view !== "set"
      y: head.visible ? head.y + head.height : tabs.height
      width: parent.width
      height: visible ? Skin.wpx(50) : 0
      Rectangle { x: Skin.wpx(4); y: Skin.wpx(2); width: parent.width - 2 * x; height: parent.height - Skin.wpx(6); color: Skin.worn.hover; border.width: Math.max(1, Math.round(root.unit * Skin.dpr) / Skin.dpr); border.color: Skin.worn.dim }
      WinampLine {
        x: Skin.wpx(12)
        y: Skin.wpx(5)
        width: leave.x - x - root.gap
        height: Skin.wpx(20)
        color: Skin.worn.accent
        text: WinampEngine.askedLeft > 1 ? "Checking YouTube link (" + WinampEngine.askedLeft + " left)…" : "Checking YouTube link…"
      }
      WinampLine {
        id: leave
        x: parent.width - width - Skin.wpx(14)
        y: Skin.wpx(5)
        height: Skin.wpx(20)
        size: 16
        color: leaveArea.containsMouse ? Skin.worn.accent : Skin.worn.dim
        text: "\u00d7"
        MouseArea { id: leaveArea; anchors.fill: parent; anchors.margins: -Skin.wpx(5); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Stop checking"; onClicked: WinampEngine.stopAsking() }
      }
      // Blocks that run along, as progress was drawn in 1999. Calm: they stand still.
      Row {
        id: blocks
        readonly property real each: root.px(4)
        readonly property int count: Math.max(6, Math.floor((parent.width - Skin.wpx(24)) / (each + root.px(1))))
        property int head: 0
        x: Skin.wpx(12)
        y: Skin.wpx(29)
        spacing: root.px(1)
        Timer { interval: 60; repeat: true; running: checking.visible && root.visible && Skin.motion; onTriggered: blocks.head = (blocks.head + 1) % blocks.count }
        Repeater {
          model: checking.visible ? blocks.count : 0
          Rectangle {
            required property int index
            width: blocks.each
            height: root.px(5)
            color: Skin.worn.accent
            opacity: !Skin.motion ? index % 2 ? .2 : .7 : (blocks.head - index + blocks.count) % blocks.count < 6 ? 1 - (blocks.head - index + blocks.count) % blocks.count * .13 : .15
          }
        }
      }
    }

    // A YouTube playlist that was pasted or dropped: what it is, and what to do with it.
    Item {
      id: offer
      readonly property var what: WinampEngine.offer
      readonly property bool both: !!what && !!what.song
      visible: !!what && root.view !== "set"
      y: checking.y + checking.height
      width: parent.width
      height: visible ? Skin.wpx(62) : 0
      Rectangle { x: Skin.wpx(4); y: Skin.wpx(2); width: parent.width - 2 * x; height: parent.height - Skin.wpx(6); color: Skin.worn.hover; border.width: Math.max(1, Math.round(root.unit * Skin.dpr) / Skin.dpr); border.color: Skin.worn.dim }
      WinampLine {
        x: Skin.wpx(12)
        y: Skin.wpx(5)
        width: gone.x - x - root.gap
        height: Skin.wpx(20)
        color: Skin.worn.accent
        text: !offer.what ? "" : "\u201c" + offer.what.title + "\u201d \u00b7 " + offer.what.tracks.length + (offer.what.total > offer.what.tracks.length ? " of " + offer.what.total : "") + " tracks (YouTube)"
      }
      WinampLine {
        id: gone
        x: parent.width - width - Skin.wpx(14)
        y: Skin.wpx(5)
        height: Skin.wpx(20)
        size: 16
        color: goneArea.containsMouse ? Skin.worn.accent : Skin.worn.dim
        text: "\u00d7"
        MouseArea { id: goneArea; anchors.fill: parent; anchors.margins: -Skin.wpx(5); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Close"; onClicked: WinampEngine.nextOffer() }
      }
      Row {
        x: Skin.wpx(12)
        y: Skin.wpx(28)
        spacing: Skin.wpx(4)
        Repeater {
          model: !offer.what ? [] : offer.both ? [["song", "THIS SONG"], ["all", "FULL PLAYLIST (" + offer.what.tracks.length + ")"]]
            : [["play", "PLAY NOW"], ["queue", typeof offer.what.how === "function" ? "+ THIS LIST" : "+ QUEUE"], ["save", "SAVE TO LIB"]]
          WinampKey { required property var modelData; height: Skin.wpx(24); unit: root.unit; label: modelData[1]; onClicked: root.model.answerOffer(modelData[0]) }
        }
      }
    }

    ListView {
      id: list
      objectName: "winamp-list"
      visible: root.view !== "set"
      y: offer.y + offer.height
      width: parent.width
      height: parent.height - y
      clip: true
      interactive: false
      model: slots
      cacheBuffer: 200
      reuseItems: true
      property real wanted: 0
      readonly property real most: Math.max(0, contentHeight - height)
      function snap(y) { contentY = Math.round(Math.max(originY, Math.min(originY + most, y)) * Skin.dpr) / Skin.dpr }
      function page(way) { snap(contentY + way * (height - Skin.wpx(40))) }
      // Back to where this place was left, once enough of it is there.
      function come() {
        if (wanted > 0 && most >= wanted) { snap(wanted); wanted = 0 }
        else if (wanted === 0 && contentY > originY + most) snap(contentY)
        near()
      }
      function near() {
        if (!root.model || root.shaded || !root.service || contentY < originY + most - height) return
        if (!root.model.connected) return
        if (root.view === "pl") root.model.loadMore()
        else if (root.view === "lib" && root.sub === "" && root.service.playlistsNext !== "" && !root.service.playlistsLoading) root.service.loadMorePlaylists()
        else if (root.view === "lib" && ["albums", "artists", "shows"].indexOf(root.sub) >= 0 && root.service.libraryNext(root.sub) !== "" && !root.service.libraryLoading(root.sub))
          root.service.loadLibrary(root.sub, true)
      }
      onContentYChanged: near()
      Connections { target: root; function onPlaceChanged() { list.contentY = list.originY } }
      WinampScroll { list: list; onMoved: list.wanted = 0 }

      delegate: Loader {
        id: slot
        required property int index
        readonly property var row: root.rows[index] || null
        width: ListView.view.width
        height: root.highOf(row)
        sourceComponent: !row ? null : row.kind === "song" ? songRow : row.kind === "nav" ? navRow : row.kind === "cards" ? cardRow : wordRow
      }
    }

    Component {
      id: songRow
      Item {
        id: line
        readonly property var row: parent ? parent.row : null
        readonly property int slot: parent ? parent.index : -1
        readonly property var song: row && row.kind === "song" ? row.item : null
        readonly property bool now: !!song && !!root.model.currentUri && song.uri === root.model.currentUri
        readonly property bool picked: !!song && root.model.picked[root.model.keyOf(song)] === true
        readonly property bool over: area.containsMouse || tools.over
        // Queued a moment ago.
        readonly property bool fresh: !!song && root.model.kind === "queue" && WinampEngine.landed[song.entryKey] === true
        readonly property color ink: picked ? Skin.worn.nowInk : now || over || fresh ? Skin.worn.accent : Skin.worn.listInk || Skin.worn.ink
        Rectangle { anchors.fill: parent; color: line.picked ? Skin.worn.sel || Skin.worn.hover : Skin.worn.hover; visible: line.picked || line.over || line.fresh || root.under(line.slot, 0) }
        Rectangle { visible: line.fresh; width: root.px(2); height: parent.height; color: Skin.worn.gold || Skin.worn.accent }
        Item { id: origin; visible: root.model.sources > 1; width: visible ? Skin.wpx(20) : 0 }
        WinampLine {
          readonly property string source: WinampLibrary.sourceOf(line.song)
          visible: origin.visible
          x: root.gap + Math.round((Skin.wpx(16) / 2 - root.inkMiddle(source)) * Skin.dpr) / Skin.dpr
          height: parent.height
          size: 12
          elide: Text.ElideNone
          color: line.picked ? line.ink : Skin.worn.dim
          text: !line.song ? "" : root.signs[source]
        }
        WinampLine {
          x: root.gap + origin.width
          width: (tools.visible ? tools.x : tally.text !== "" ? tally.x : time.x) - x - root.gap
          height: parent.height
          color: line.ink
          text: !line.song ? "" : line.row.at + 1 + ". " + (line.song.subtitle ? line.song.subtitle + " - " : "") + line.song.name
        }
        WinampLine {
          // How often you played it, and its stars.
          id: tally
          readonly property string id: WinampHistory.idOf(line.song)
          readonly property int plays: WinampHistory.plays(id)
          readonly property int stars: WinampHistory.stars(id)
          readonly property bool roomy: root.model.own && root.view === "pl" || line.width >= Skin.wpx(420)
          x: Math.min(time.x, line.width - root.gap - Skin.wpx(36)) - width - Skin.wpx(10)
          visible: text !== "" && !tools.visible
          height: parent.height
          size: 12
          color: line.picked ? line.ink : Skin.worn.dim
          text: !roomy ? "" : [stars ? stars + "\uDB81\uDCCE" : "", plays ? plays + "\u00d7" : ""].filter(Boolean).join("  ")
        }
        WinampLine {
          id: time
          x: parent.width - width - root.gap
          height: parent.height
          color: line.ink
          text: line.song ? root.model.clock((line.song.durationMs || 0) / 1000) : ""
        }
        MouseArea {
          id: area
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onPressed: function(mouse) {
            if (!line.song) return
            root.letGo()
            root.put(line.slot, 0)
            if (mouse.button === Qt.RightButton) {
              var at = mapToItem(null, mouse.x, mouse.y)
              root.model.openSongMenu(line.song, line.row.at, at.x, at.y)
            } else root.model.pick(line.row.at, mouse.modifiers)
          }
          onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton && !(mouse.modifiers & Qt.ControlModifier) && line.song) root.model.playAt(line.row.at) }
        }
        Row {
          id: tools
          readonly property bool over: play.over || heart.over || queue.over || remove.over
          visible: line.over && !!line.song
          x: time.x - width - Skin.wpx(6)
          height: parent.height
          spacing: 0
          Sign { id: play; text: "\uDB81\uDC0A"; name: "Play"; ink: line.ink; onChosen: root.model.playAt(line.row.at) }
          Sign {
            id: heart
            readonly property bool saved: WinampEngine.isLiked(line.song)
            text: saved ? "\uDB80\uDED1" : "\uDB80\uDED5"
            name: saved ? "Remove from Liked Songs" : "Save to Liked Songs"
            ink: line.ink
            onChosen: WinampEngine.toggleLiked(line.song)
          }
          Sign { id: queue; visible: root.model.kind !== "queue" || root.view !== "pl"; text: "\uDB81\uDC15"; name: "Add to queue"; ink: line.ink; onChosen: WinampEngine.enqueue([line.song]) }
          Sign { id: remove; visible: root.view === "pl" && root.model.editable; text: "\uDB80\uDD56"; name: root.model.kind === "queue" ? "Remove from queue" : "Remove from playlist"; ink: line.ink; onChosen: root.model.remove([line.song]) }
        }
      }
    }
    component Sign: Item {
      id: sign
      property alias text: glyph.text
      property string name: ""
      property color ink: Skin.worn.ink
      readonly property bool over: spot.containsMouse
      signal chosen()
      width: visible ? Skin.wpx(20) : 0
      height: parent.height
      WinampLine { id: glyph; anchors.fill: parent; size: 14; elide: Text.ElideNone; horizontalAlignment: Text.AlignHCenter; color: sign.over ? Skin.worn.accent : sign.ink }
      MouseArea { id: spot; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: sign.name; onClicked: sign.chosen() }
    }

    Component {
      id: navRow
      Row {
        id: pair
        readonly property var row: parent ? parent.row : null
        readonly property int slot: parent ? parent.index : -1
        Repeater {
          model: pair.row && pair.row.items && pair.row.kind === "nav" ? pair.row.items.length : 0
          Item {
            id: nav
            required property int index
            readonly property var spec: pair.row && pair.row.items ? pair.row.items[index] || null : null
            readonly property bool from: !!spec && !!spec.item && !!root.model.playingFrom && spec.item.uri === root.model.playingFrom
            readonly property color ink: hover.containsMouse || root.under(pair.slot, index) || from ? Skin.worn.accent : Skin.worn.listInk || Skin.worn.ink
            width: Math.floor(root.room / root.listColumns * Skin.dpr) / Skin.dpr
            height: Skin.wpx(24)
            Rectangle { anchors.fill: parent; color: Skin.worn.hover; visible: hover.containsMouse || root.under(pair.slot, nav.index) }
            WinampLine { id: icon; x: root.gap; width: nav.spec && nav.spec.icon ? Skin.wpx(24) : 0; height: parent.height; size: 16; elide: Text.ElideNone; color: nav.ink; text: nav.spec && nav.spec.icon || "" }
            WinampLine { x: icon.x + icon.width; width: note.x - x - root.gap - (lamp.visible ? lamp.width + root.gap : 0); height: parent.height; color: nav.ink; text: nav.spec ? nav.spec.text : "" }
            WinampChevron { id: lamp; visible: nav.from; forward: true; unit: root.unit; color: nav.ink; x: note.x - width - root.gap; y: Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr }
            WinampLine { id: note; x: parent.width - width - root.gap; height: parent.height; size: 12; color: hover.containsMouse ? nav.ink : Skin.worn.listDim || Skin.worn.dim; text: nav.spec ? nav.spec.note || "" : "" }
            MouseArea {
              id: hover
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                  var at = mapToItem(null, mouse.x, mouse.y)
                  if (nav.spec.item) root.model.openThingMenu(nav.spec.item, at.x, at.y)
                } else root.open(pair.row, nav.index)
              }
            }
          }
        }
      }
    }

    Component {
      id: cardRow
      Row {
        id: cards
        readonly property var row: parent ? parent.row : null
        readonly property int slot: parent ? parent.index : -1
        x: root.gap
        spacing: root.gap
        Repeater {
          model: cards.row && cards.row.kind === "cards" ? cards.row.items.length : 0
          Item {
            id: card
            required property int index
            readonly property var thing: cards.row && cards.row.items ? cards.row.items[index] || null : null
            readonly property bool over: cardArea.containsMouse || playArea.containsMouse
            readonly property bool lit: over || root.under(cards.slot, index) || !!thing && !!root.model.playingFrom && thing.uri === root.model.playingFrom
            readonly property real side: root.sideways ? Math.round(46 * root.unit * Skin.dpr) / Skin.dpr : root.tile
            width: root.tile
            height: root.highOf(cards.row) - root.gap
            Item {
              id: well
              visible: root.pictures
              width: visible ? card.side : 0
              height: width
              NineSlice { anchors.fill: parent; settled: false; unit: root.unit; art: Skin.wornArt("list"); slice: 2 }
              RetryImage {
                id: cardArt
                anchors.fill: parent
                anchors.margins: 2 * root.unit
                requestedSource: card.thing ? String(card.thing.imageUrl || "") : ""
                sourceSize.width: Math.ceil(width * Skin.dpr)
                sourceSize.height: Math.ceil(width * Skin.dpr)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
              }
              WinampLine {
                anchors.centerIn: parent
                visible: cardArt.status !== Image.Ready
                size: 20
                color: Skin.worn.dim
                text: card.thing && card.thing.type === "artist" ? "\uDB80\uDC04" : card.thing && card.thing.type === "album" ? "\uDB80\uDC25" : "\ue901"
              }
              Rectangle { anchors.fill: parent; color: "transparent"; visible: root.under(cards.slot, card.index); border.width: root.unit; border.color: Skin.worn.accent }
            }
            Column {
              x: root.sideways && root.pictures ? card.side + root.gap : 0
              y: root.sideways ? Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr : root.pictures ? card.side + Skin.wpx(4) : 0
              width: parent.width - x
              Text {
                width: parent.width
                text: card.thing ? card.thing.name : ""
                color: card.lit ? Skin.worn.accent : Skin.worn.listInk || Skin.worn.ink
                font.family: Skin.family
                font.pixelSize: Skin.wfont(13)
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
                wrapMode: root.sideways ? Text.Wrap : Text.NoWrap
                maximumLineCount: root.sideways ? 2 : 1
                elide: Text.ElideRight
                lineHeightMode: Text.FixedHeight
                lineHeight: Skin.wpx(root.sideways ? 18 : 20)
              }
              WinampLine {
                width: parent.width
                height: Skin.wpx(16)
                size: 12
                color: Skin.worn.listDim || Skin.worn.dim
                text: !card.thing ? "" : card.thing.type === "playlist" && card.thing.total ? card.thing.total + (card.thing.total === 1 ? " song" : " songs") : card.thing.subtitle || ""
              }
            }
            MouseArea {
              id: cardArea
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(mouse) {
                if (!card.thing) return
                if (mouse.button === Qt.RightButton) {
                  var at = mapToItem(null, mouse.x, mouse.y)
                  if (card.thing.kind === "context") root.model.openThingMenu(card.thing, at.x, at.y)
                } else root.open(cards.row, card.index)
              }
            }
            WinampArt {
              visible: card.over && root.pictures && !!card.thing && ["show", "artist"].indexOf(card.thing.type) < 0
              art: playArea.pressed ? "t-play-down" : "t-play"
              unit: root.unit
              x: card.side - width - 3 * root.unit
              y: card.side - height - 3 * root.unit
              MouseArea {
                id: playArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: "Play"
                onClicked: root.panel.activateMedia(card.thing, [card.thing], "")
              }
            }
          }
        }
      }
    }

    Component {
      id: wordRow
      Item {
        id: words
        readonly property var row: parent ? parent.row : null
        readonly property int slot: parent ? parent.index : -1
        readonly property bool head: !!row && (row.kind === "head" || row.kind === "shelf")
        WinampLine {
          id: label
          visible: words.head
          x: root.gap
          width: Math.min(implicitWidth, parent.width - 2 * root.gap - (key.visible ? key.width + root.gap : 0))
          height: parent.height
          font.bold: true
          size: words.row && words.row.kind === "shelf" ? 14 : 13
          color: Skin.worn.gold || Skin.worn.accent
          text: words.row && words.head ? words.row.text : ""
        }
        Trim {
          visible: !!words.row && words.row.kind === "shelf" && words.row.text !== ""
          x: label.x + label.width + Skin.wpx(12)
          y: Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr
          width: Math.max(0, (key.visible ? key.x - root.gap : parent.width - root.gap) - x)
        }
        WinampLine {
          visible: !!words.row && words.row.kind === "head"
          x: (key.visible ? key.x : parent.width) - width - root.gap
          height: parent.height
          size: 12
          color: Skin.worn.dim
          text: words.row && words.row.note || ""
        }
        WinampKey {
          id: key
          visible: !!words.row && (words.row.more === true || words.row.create === true)
          x: parent.width - width - root.gap
          y: Math.round((parent.height - height) / 2 * Skin.dpr) / Skin.dpr
          height: root.px(12)
          unit: root.unit
          label: !words.row ? "" : words.row.create ? "NEW" : words.row.open ? "LESS" : "ALL"
          hint: words.row && words.row.create ? "New playlist" : ""
          onClicked: {
            if (words.row.create) root.model.ask("playlist")
            else root.model.opened = words.row.open ? "" : words.row.id
          }
        }
        WinampLine {
          visible: !!words.row && words.row.kind === "more"
          x: root.gap
          width: parent.width - 2 * root.gap
          height: parent.height
          color: moreArea.containsMouse || root.under(words.slot, 0) ? Skin.worn.accent : Skin.worn.listDim || Skin.worn.dim
          text: words.row && words.row.text || ""
          MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: words.row.act() }
        }
        Text {
          visible: !!words.row && words.row.kind === "note"
          x: Skin.wpx(12)
          y: Skin.wpx(12)
          width: parent.width - 2 * x
          text: words.row && words.row.text || ""
          color: Skin.worn.listDim || Skin.worn.dim
          font.family: Skin.family
          font.pixelSize: Skin.wfont(13)
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
        }
      }
    }

    Loader {
      id: settings
      active: root.view === "set" && !root.shaded
      y: tabs.height + Skin.wpx(4)
      width: parent.width
      height: parent.height - y
      sourceComponent: WinampSettings { model: root.model; unit: root.unit }
    }
  }

  // The scroll handle rides on the right rail, over the picture.
  readonly property Item flick: settings.item ? settings.item.flick : list
  HoverHandler { id: hovering }
  Item {
    id: track
    readonly property string cursorRole: "pvscroll"
    readonly property real most: root.flick ? Math.max(0, root.flick.contentHeight - root.flick.height) : 0
    visible: !root.shaded && most > 1 && (hovering.hovered || thumb.held)
    x: root.width - root.rail + root.px(1)
    y: root.head + (root.view === "set" ? settings.y : list.y)
    width: root.px(8)
    height: root.height - root.foot - y
    WinampArt {
      id: thumb
      property bool held: grab.pressed
      art: "thumb"
      unit: root.unit
      y: Math.round((track.most ? Math.max(0, Math.min(1, (root.flick.contentY - root.flick.originY) / track.most)) : 0) * (track.height - height) / root.unit) * root.unit
    }
    MouseArea {
      id: grab
      anchors.fill: parent
      property real off: 0
      function to(at) {
        var y = root.flick.originY + Math.max(0, Math.min(1, (at - off) / Math.max(1, track.height - thumb.height))) * track.most
        root.flick.contentY = Math.round(y * Skin.dpr) / Skin.dpr
      }
      onPressed: function(mouse) {
        list.wanted = 0
        off = mouse.y >= thumb.y && mouse.y < thumb.y + thumb.height ? mouse.y - thumb.y : thumb.height / 2
        to(mouse.y)
      }
      onPositionChanged: function(mouse) { if (pressed) to(mouse.y) }
    }
  }

  // --- the bottom bar: the skin's own picture, with places to press ------------
  component Spot: MouseArea {
    property real ax: 0
    property bool fromRight: false
    property real ay: 0
    property real aw: 23
    property real ah: 18
    property string name: ""
    visible: !root.shaded
    x: fromRight ? root.width - (ax + aw) * root.unit : ax * root.unit
    y: root.height - (38 - ay) * root.unit
    width: aw * root.unit
    height: ah * root.unit
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: name
  }
  Spot { id: addSpot; ax: 12; ay: 8; name: "Add"; onClicked: root.model.barMenu("add", addSpot) }
  Spot { id: remSpot; ax: 41; ay: 8; name: "Remove"; onClicked: root.model.barMenu("rem", remSpot) }
  Spot { id: selSpot; ax: 70; ay: 8; name: "Pick"; onClicked: root.model.barMenu("sel", selSpot) }
  Spot { id: miscSpot; ax: 99; ay: 8; name: "Sort"; onClicked: root.model.barMenu("misc", miscSpot) }
  Spot { id: optsSpot; ax: 22; ay: 8; fromRight: true; name: "Playlist options"; onClicked: root.model.barMenu("list", optsSpot) }
  Repeater {
    model: ["prev", "play", "pause", "stop", "next", "eject"]
    Spot {
      required property string modelData
      required property int index
      ax: 136 - 9.6 * index
      ay: 23
      aw: 9
      ah: 8
      fromRight: true
      name: modelData
      onClicked: root.model.deck(modelData)
    }
  }
  Spot { ax: 8; ay: 1; aw: 9; ah: 5; fromRight: true; name: "Page up"; onClicked: list.page(-1) }
  Spot { ax: 8; ay: 7; aw: 9; ah: 5; fromRight: true; name: "Page down"; onClicked: list.page(1) }
  component Readout: WinampWord {
    property real low: 0
    visible: !root.shaded
    unit: root.unit
    y: root.height - (low + 4) * root.unit - Math.round(height / 2 * Skin.dpr) / Skin.dpr
    color: Skin.worn.boxInk || Skin.worn.ink
  }
  Readout {
    x: root.width - 142 * root.unit
    width: (Skin.pack && Skin.pack.plTimesW > 0 ? Skin.pack.plTimesW : 88) * root.unit
    height: Math.max(1, Math.round(8 * root.unit))
    low: 20
    clip: true
    verticalAlignment: Text.AlignVCenter
    fontSizeMode: Text.HorizontalFit
    minimumPixelSize: Math.max(1, Math.round(5 * root.unit))
    elide: Text.ElideRight
    text: root.model ? root.model.times : ""
  }
  Readout { x: root.width - 67 * root.unit - width; low: 7; text: root.service && root.model.hasTrack ? String(Math.floor(root.model.player.positionSeconds / 60)) : "" }
  Readout {
    x: root.width - 54 * root.unit - width
    low: 7
    readonly property int sec: root.service ? Math.floor(root.model.player.positionSeconds) % 60 : 0
    text: root.service && root.model.hasTrack ? (sec < 10 ? "0" : "") + sec : ""
  }
}
