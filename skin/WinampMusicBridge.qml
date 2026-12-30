pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "."

// How scripts/omamp (and the agents that use it) talk to the player that is running:
// omarchy-shell itskaitou.omamp.music status | control | apiStart | apiPoll
// Spotify is asked by the player itself, for the few things listed here. Nothing of its sign-in
// is ever in an answer.
Item {
  id: root
  property var service: null

  // --- what may be asked ------------------------------------------------------------
  readonly property var allowed: ({
    GET: [/^\/me$/, /^\/search$/, /^\/me\/playlists$/, /^\/me\/tracks(\/contains)?$/, /^\/me\/player(\/(queue|devices|currently-playing|recently-played))?$/,
      /^\/playlists\/[A-Za-z0-9]{1,64}(\/(items|tracks))?$/, /^\/users\/[A-Za-z0-9._%-]{1,96}\/playlists$/,
      /^\/artists\/[A-Za-z0-9]{1,64}(\/(albums|top-tracks|related-artists))?$/, /^\/albums\/[A-Za-z0-9]{1,64}(\/tracks)?$/, /^\/tracks\/[A-Za-z0-9]{1,64}$/],
    POST: [/^\/me\/playlists$/, /^\/users\/[A-Za-z0-9._%-]{1,96}\/playlists$/, /^\/playlists\/[A-Za-z0-9]{1,64}\/(items|tracks)$/, /^\/me\/player\/(queue|next|previous)$/],
    PUT: [/^\/me\/player(\/(play|pause|seek|volume|shuffle|repeat))?$/]
  })
  function may(method, path) {
    path = String(path)
    if (!Object.prototype.hasOwnProperty.call(allowed, method) || path.indexOf("..") >= 0 || /%(2e|2f|5c|25|00)/i.test(path)) return false
    return allowed[method].some(function(one) { return one.test(path) })
  }
  function parsed(text, what) {
    if (String(text || "") === "") return null
    if (text.length > 100000) throw new Error(what + " is too long")
    var value = JSON.parse(text)
    if (value === null) return null
    if (typeof value !== "object" || Array.isArray(value)) throw new Error(what + " must be an object")
    return value
  }
  function flat(query) {
    for (var name in query || ({}))
      if (["string", "number", "boolean"].indexOf(typeof query[name]) < 0 || !/^[a-z_]{1,40}$/.test(name)) throw new Error("query takes plain values only")
    return query
  }
  // Who you are to Spotify stays here, and so would anything that looks like a key.
  function clean(value) {
    if (Array.isArray(value)) return value.map(clean)
    if (!value || typeof value !== "object") return value
    var out = ({})
    for (var name in value)
      if (!/^(email|birthdate|explicit_content|available_markets|authorization|cookie|.*(token|secret|password).*)$/i.test(name)) out[name] = clean(value[name])
    return out
  }

  property var jobs: ({})
  property int serial: 0
  function start(method, path, queryText, bodyText) {
    method = String(method).toUpperCase()
    if (!may(method, path)) return "error: not allowed: " + method.slice(0, 10) + " " + String(path).slice(0, 80)
    var query = null, body = null
    try { query = flat(parsed(queryText, "query")); body = parsed(bodyText, "body") } catch (problem) { return "error: " + problem.message }
    if (!service || !service.accountConnected) return "error: Spotify is not connected"
    sweep()
    if (Object.keys(jobs).length >= 32) return "error: too many requests at once"
    var id = "j" + (++serial) + Math.random().toString(36).slice(2, 10), job = { done: false, ok: false, data: null, error: "", at: Date.now() }
    jobs[id] = job
    expire.start()
    try {
      service.apiAction(method, String(path), query, body, "", function(ok, payload) {
        job.done = true
        job.ok = ok === true
        job.data = job.ok ? root.clean(payload) : null
        job.error = job.ok ? "" : String(root.service && root.service.lastError || "Spotify did not answer")
        job.at = Date.now()
      })
    } catch (problem) { delete jobs[id]; return "error: the player could not ask Spotify" }
    return id
  }
  function poll(id) {
    var job = Object.prototype.hasOwnProperty.call(jobs, id) ? jobs[id] : null
    if (!job) return JSON.stringify({ done: true, ok: false, data: null, error: "No such request, or it was read already" })
    if (job.done) delete jobs[id]
    return JSON.stringify({ done: job.done, ok: job.ok, data: job.data, error: job.error })
  }
  function sweep() {
    var now = Date.now()
    for (var id in jobs) if (Math.abs(now - jobs[id].at) > 60000) delete jobs[id]
  }
  Timer { id: expire; interval: 20000; repeat: true; onTriggered: { root.sweep(); if (!Object.keys(root.jobs).length) stop() } }

  // --- the player itself ------------------------------------------------------------
  function status() {
    var s = WinampEngine.player
    if (!s) return JSON.stringify({ connected: false, playing: false, source: "" })
    var id = String(s.currentTrackId || ""), uri = id && id.indexOf(":") < 0 ? "spotify:track:" + id : id || String(s.currentUri || ""), song = WinampEngine.current
    return JSON.stringify({ connected: !!service && service.accountConnected === true, playing: s.playing === true, source: WinampEngine.session ? WinampEngine.source : uri ? "spotify" : "",
      trackId: id, uri: uri, link: WinampEngine.here ? String(song.externalUrl || "") : id ? "https://open.spotify.com/track/" + id : "",
      title: String(s.title || ""), artist: String(s.artist || ""), album: String(s.album || ""), positionSeconds: Math.round(WinampHistory.placeOf(s) * 10) / 10,
      lengthSeconds: Math.round((Number(s.lengthSeconds) || 0) * 10) / 10, volume: Math.round((Number(s.volume) || 0) * 100), shuffle: s.shuffle === true,
      repeat: !WinampEngine.session && WinampRepeat.active ? "track" : String(s.repeatMode || "off"), device: String(s.playbackDeviceName || ""), skin: Skin.pack ? String(Skin.pack.id || "") : "none", mode: Skin.winampMode,
      userId: String(service && service.currentUserId || ""),
      // A queue with songs from more than Spotify is kept by the player; Spotify's own is asked of Spotify.
      ownQueue: WinampEngine.session, queueLength: WinampEngine.upcomingCount,
      queue: WinampEngine.upcoming.slice(0, 50).map(function(one) { return { uri: one.uri, title: String(one.name || ""), artist: String(one.subtitle || ""), source: WinampLibrary.sourceOf(one) } }) })
  }
  function number(text, low, high) {
    if (!/^\d{1,7}(\.\d{1,3})?$/.test(String(text))) return -1
    var value = Number(text)
    return value >= low && value <= high ? value : -1
  }
  function control(cmd, arg) {
    var s = WinampEngine.player, value, ours = WinampEngine.session
    arg = String(arg === undefined ? "" : arg)
    // Something in the library was changed from outside.
    if (cmd === "library") { WinampLibrary.revision++; if (WinampLibrary.watched) WinampLibrary.refresh(); return "ok" }
    if (!ours && (!s || !s.accountConnected)) return cmd === "play" ? "error: Nothing is ready to play" : "error: Spotify is not connected"
    if (ours && cmd === "repeat" && ["off", "track", "context"].indexOf(arg) >= 0) { WinampEngine.repeatMode = arg; return "ok" }
    if (ours && cmd === "refresh") { if (WinampEngine.canSpotify) service.loadPlaybackState(); return "ok" }
    if (cmd === "playUri" && !WinampEngine.canSpotify) return "error: Spotify is not connected"
    if (cmd === "play" || cmd === "pause") { if (s.playing !== (cmd === "play")) s.togglePlayback() }
    else if (cmd === "toggle") s.togglePlayback()
    else if (cmd === "next") s.next()
    else if (cmd === "prev") s.previous()
    else if (cmd === "refresh") { s.loadPlaybackState(); s.loadQueue(undefined, undefined, true) }
    else if (cmd === "seek") {
      if ((value = number(arg, 0, 1000000)) < 0) return "error: seek takes seconds"
      s.seekSeconds(value)
    } else if (cmd === "volume") {
      if ((value = number(arg, 0, 100)) < 0) return "error: volume takes 0 to 100"
      s.setVolume(value / 100)
    } else if (cmd === "shuffle") {
      if (arg !== "on" && arg !== "off") return "error: shuffle takes on or off"
      s.setShuffle(arg === "on")
    } else if (cmd === "repeat") {
      if (["off", "track", "context"].indexOf(arg) < 0) return "error: repeat takes off, track or context"
      repeat(arg)
    } else if (cmd === "queue" || cmd === "playUri") {
      var match = /^spotify:(track|album|playlist|artist|episode|show):([A-Za-z0-9]{1,64})$/.exec(arg)
      if (!match || cmd === "queue" && match[1] !== "track" && match[1] !== "episode") return "error: " + cmd + " takes a spotify: address"
      var song = match[1] === "track" || match[1] === "episode"
      var item = { kind: song ? "item" : "context", type: match[1], id: match[2], uri: arg, name: "", subtitle: "", artists: [], durationMs: 0 }
      if (cmd === "queue" && ours) WinampEngine.gather([arg], function(songs, problem) { if (songs.length) WinampEngine.enqueue(songs); else WinampEngine.problem(problem) })
      else if (cmd === "queue") s.addToQueue(item)
      else service.playItem(item, song ? [item] : [], "")
    } else return "error: no such command: " + String(cmd).slice(0, 40)
    return "ok"
  }
  // Songs from anywhere, by address: a job, as finding out what they are can take a moment.
  function bring(how, text) {
    var items = null
    try { items = JSON.parse(text).items } catch (problem) { }
    if (how !== "play" && how !== "queue") return "error: bring takes play or queue"
    if (!Array.isArray(items) || !items.length || items.length > 5000 || items.some(function(one) { return typeof one !== "string" || one.length > 5000 })) return "error: bring takes a list of addresses"
    sweep()
    if (Object.keys(jobs).length >= 32) return "error: too many requests at once"
    var id = "j" + (++serial) + Math.random().toString(36).slice(2, 10), job = { done: false, ok: false, data: null, error: "", at: Date.now() }
    jobs[id] = job
    expire.start()
    WinampEngine.gather(items, function(songs, problem) {
      job.done = true
      job.at = Date.now()
      job.ok = songs.length > 0
      job.error = job.ok ? "" : problem || "There is nothing to play in that"
      job.data = { songs: songs.length, first: songs.length ? { title: String(songs[0].name || ""), artist: String(songs[0].subtitle || ""), uri: songs[0].uri } : null, left_out: problem }
      if (!songs.length) return
      if (how === "queue") WinampEngine.enqueue(songs)
      else if (!WinampEngine.playList(songs, 0, items.length === 1 && /^(local|omamp:playlist:\d+)$/.test(items[0]) ? items[0] : "")) WinampEngine.playSpotifyList(songs)
    })
    return id
  }
  // As the service's own repeat key does, straight to one mode.
  function repeat(mode) {
    var s = service
    if (mode === "off" && WinampRepeat.active) { WinampRepeat.disable(); if (s.repeatMode === "off") return }
    var told = s.remotePlayback
    var radio = !!told && (told.contextType === "track" || !!(told.disallows && (told.disallows.toggling_repeat_context === true || told.disallows.toggling_repeat_track === true)))
    if (mode === "track" && radio && s.sonosControlAvailable !== true) { WinampRepeat.enable(s); return }
    if (mode !== "track" && WinampRepeat.active) WinampRepeat.disable()
    if (s.repeatMode === mode) return
    if (s.sendSonosControl("mode", s.sonosPlayMode(mode, s.shuffle))) return
    if (!s.useRemotePlayback && s.hasLocalPlayer && s.activePlayer.loopSupported)
      s.activePlayer.loopState = mode === "track" ? MprisLoopState.Track : mode === "context" ? MprisLoopState.Playlist : MprisLoopState.None
    else s.remotePlayerAction("PUT", "/me/player/repeat", s.controlQuery({ state: mode }))
  }

  IpcHandler {
    target: "itskaitou.omamp.music"
    function status(): string { return root.status() }
    function control(cmd: string, arg: string): string { return root.control(cmd, arg) }
    function bring(how: string, items: string): string { return root.bring(how, items) }
    function apiStart(method: string, path: string, query: string, body: string): string { return root.start(method, path, query, body) }
    function apiPoll(job: string): string { return root.poll(job) }
  }
}
