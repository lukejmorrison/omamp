pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The songs, playlists and likes kept on this computer, and what YouTube says about a link
// (scripts/omamp-library.py). The helper runs while a window wants something of it and a little
// longer; the lists stay here, so a window that opens has them at once.
Item {
  id: root
  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("../scripts/omamp-library.py")).replace(/^file:\/\//, ""))

  // --- asking ---------------------------------------------------------------------
  property var waiting: ({})
  property int serial: 0
  property int open: 0
  property var early: []
  // done(ok, data, error), progress({ done, total }). Returns a number to drop the question with.
  function ask(request, done, progress) {
    var n = ++serial
    request.n = n
    waiting[n] = { done: done, progress: progress }
    open++
    rest.stop()
    if (!helper.running) helper.running = true
    // While the shell itself still loads nothing starts yet; what is asked then waits.
    if (helper.processId === null) early.push(request)
    else helper.write(JSON.stringify(request) + "\n")
    return n
  }
  // The answer is not wanted any more.
  function drop(n) { if (waiting[n]) waiting[n].done = waiting[n].progress = null }
  function hear(line) {
    var said = null
    try { said = JSON.parse(line) } catch (error) { return }
    var one = waiting[said.n]
    if (!one) return
    if (said.progress) { if (one.progress) one.progress(said.progress); return }
    delete waiting[said.n]
    open--
    if (open <= 0) rest.restart()
    if (one.done) one.done(said.ok === true, said.data, String(said.error || ""))
  }
  Process {
    id: helper
    stdinEnabled: true
    command: ["python3", "-I", root.script, "serve"]
    stdout: SplitParser { onRead: function(line) { root.hear(line) } }
    onStarted: { var list = root.early; root.early = []; list.forEach(function(one) { helper.write(JSON.stringify(one) + "\n") }) }
    onExited: {
      root.early = []
      var left = root.waiting
      root.waiting = ({})
      root.open = 0
      for (var n in left) if (left[n].done) left[n].done(false, null, "The library on this computer did not answer.")
    }
  }
  property bool watched: false
  Timer { id: rest; interval: 90000; onTriggered: if (root.open <= 0 && !root.watched) helper.running = false }
  onWatchedChanged: if (watched) { refresh(); if (!looked) { looked = true; rescan(true) } } else if (open <= 0) rest.restart()

  // --- what is here ---------------------------------------------------------------
  property bool loaded: false
  property bool looked: false
  property var folders: []
  property int count: 0
  property var playlists: []
  property var likes: []
  property var liked: ({})
  property bool youtube: true
  property string quality: "best"
  property real volume: 0.8
  property var tools: null
  // Goes up when the songs on this computer have changed.
  property int revision: 0
  signal changed()
  function refresh(then) {
    ask({ "do": "state" }, function(ok, data) {
      if (ok) {
        var before = root.count, map = ({})
        data.likes.forEach(function(song) { map[song.uri] = true })
        root.folders = data.folders
        root.playlists = data.playlists
        root.likes = data.likes
        root.liked = map
        root.youtube = data.youtube
        root.quality = data.quality
        if (!root.loaded) root.volume = data.volume
        root.count = data.count
        root.loaded = true
        if (before !== data.count) root.revision++
        root.changed()
      }
      if (then) then(ok)
    })
  }
  property bool scanning: false
  property string scanNote: ""
  function rescan(quiet) { look({ "do": "scan" }, quiet) }
  function look(request, quiet) {
    if (scanning) return
    scanning = true
    scanNote = ""
    ask(request, function(ok, data, error) {
      root.scanning = false
      root.scanNote = !ok ? error : quiet && !data.read && !data.gone ? "" : data.count + (data.count === 1 ? " song" : " songs") + (data.read ? ", " + data.read + " read" : "") + (data.gone ? ", " + data.gone + " gone" : "")
      if (ok && (data.read || data.gone)) root.revision++
      root.refresh()
    }, function(news) {
      root.scanNote = news.phase === "looking" ? "Looking for music…" : "Reading " + news.done + " of " + news.total + "…"
    })
  }
  function addFolder(path) { look({ "do": "add-folder", path: path }) }
  function removeFolder(path) { ask({ "do": "remove-folder", path: path }, function() { root.revision++; root.refresh() }) }
  function set(key, value) {
    if (key === "youtube") youtube = value === "on"
    else if (key === "quality") quality = value
    ask({ "do": "set", key: key, value: String(value) })
  }
  function keepVolume(value) { volume = value; volumeLater.restart() }
  Timer { id: volumeLater; interval: 900; onTriggered: root.set("volume", (Math.round(root.volume * 1000) / 1000)) }
  function checkTools() { ask({ "do": "tools" }, function(ok, data) { if (ok) root.tools = data }) }

  // --- likes ----------------------------------------------------------------------
  function isLiked(song) { return !!song && liked[String(song.uri)] === true }
  function setLike(song, on) {
    var map = ({})
    for (var uri in liked) if (liked[uri]) map[uri] = true
    if (on) map[song.uri] = true; else delete map[song.uri]
    liked = map
    likes = on ? [song].concat(likes) : likes.filter(function(one) { return one.uri !== song.uri })
    ask({ "do": "like", track: song, on: on }, function(ok) { if (!ok) root.refresh() })
  }

  // --- the desktop's file chooser -------------------------------------------------
  readonly property bool picking: chooser.running
  property var picked: null
  readonly property string sounds: "*.mp3 *.flac *.wav *.ogg *.oga *.opus *.m4a *.aac *.wma *.aiff *.aif *.m4b *.alac *.mka *.wv *.weba *.caf *.m3u *.m3u8"
  // what: "files", "folder" or "save"
  function pick(what, name, done) {
    if (chooser.running) return
    picked = done
    var kinds = sounds + " " + sounds.toUpperCase(), home = '"$HOME/"'
    var zenity = what === "folder" ? "--directory --title='Choose a music folder'" : what === "save" ? "--save --title='Save the playlist' --filename=\"$HOME/$1\" --file-filter='Playlists | *.m3u8 *.m3u'"
      : "--multiple --separator='\n' --title='Choose songs' --file-filter='Music | " + kinds + "' --file-filter='All files | *'"
    var kdialog = what === "folder" ? "--title 'Choose a music folder' --getexistingdirectory " + home : what === "save" ? "--title 'Save the playlist' --getsavefilename \"$HOME/$1\" '*.m3u8 *.m3u'"
      : "--title 'Choose songs' --multiple --separate-output --getopenfilename " + home + " '" + kinds + "'"
    chooser.command = ["sh", "-c", "if command -v zenity >/dev/null 2>&1; then exec zenity --file-selection " + zenity + "; elif command -v kdialog >/dev/null 2>&1; then exec kdialog " + kdialog + "; else exit 127; fi",
      "choose", String(name || "").replace(/[\/\0\n]/g, "-").replace(/^\.+/, "") || "playlist"]
    chooser.running = true
  }
  Process {
    id: chooser
    stdout: StdioCollector { id: chosen }
    onExited: function(code) {
      var done = root.picked, paths = String(chosen.text).split("\n").filter(function(line) { return line[0] === "/" })
      root.picked = null
      if (done) done(code === 0 ? paths : [], code === 127 ? "No file chooser is installed. Drop the files here instead." : "")
    }
  }

  // --- links ----------------------------------------------------------------------
  // A YouTube address in a text, or "". The helper takes it apart; this only tells links from words.
  function link(text) {
    var one = String(text || "").trim()
    return /^(https?:\/\/)?([a-z-]+\.)?(youtube\.com|youtube-nocookie\.com|youtu\.be)\/\S+$/i.test(one) && one.length < 2000 ? one : ""
  }
  // The songs, folders and lists in what was dropped or pasted: file:// addresses or paths. A folder
  // can have any name, so only what is surely something else is left out; the helper looks closely.
  function paths(items) {
    // Some file managers name this computer in the address.
    return items.map(function(one) { return String(one).replace(/^file:\/\/localhost\//i, "file:///") }).filter(function(one) {
      return (one.indexOf("file:///") === 0 || one[0] === "/") && !/\.(jpe?g|png|gif|webp|svg|bmp|pdf|txt|md|zip|rar|7z|t?gz|tar|xz|zst|mp4|mkv|mov|avi|webm|html?|json|xml|exe|iso|docx?|xlsx?|pptx?|wsz|cue|log|nfo|css|js|py|sh|qml)$/i.test(one)
    })
  }
  function sourceOf(song) {
    var uri = song ? String(song.uri || "") : ""
    return uri.indexOf("file://") === 0 ? "local" : uri.indexOf("yt:") === 0 ? "youtube" : "spotify"
  }
}
