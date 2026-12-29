pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Optional look for the player. A skin is a folder on this computer (skin.json,
// fonts, art); the plugin ships none. A skin either follows the desktop themes it
// names, or carries its own look for every theme (`defaultMode`, or "*" in
// `themes`) with its own day and night switch. With no folder, or with a theme a
// following skin does not name, `on` is false and every component here is the
// plain Omarchy one.
Item {
  id: root

  readonly property string envDirectory: Quickshell.env("OMAMP_SKIN_DIR") || Quickshell.env("OMARCHY_SPOTIFY_SKIN_DIR")
  readonly property string skinsRoot: Quickshell.env("HOME") + "/.local/share/omamp/skins"
  // Chosen skin folder name under skinsRoot, "none" for plain Omarchy, or "" to follow `omamp-classic`.
  property string activeSkin: ""
  property string defaultSlug: "omamp-classic"
  property var availableSkins: []
  readonly property string effectiveSkin: activeSkin !== "" ? activeSkin : defaultSlug
  readonly property string directory: envDirectory !== ""
    ? envDirectory
    : activeSkin === "none"
      ? ""
      : skinsRoot + "/" + (activeSkin !== "" ? activeSkin : "omamp-classic")
  readonly property bool explicitPick: envDirectory === "" && activeSkin !== "" && activeSkin !== "none"
  // What the chosen folder holds now; null for plain Omarchy or a missing skin.
  readonly property var found: directory !== "" ? parse(packFile.text) : null
  // The skin in use and the folder it came from. They change together, while `on` is
  // false (see adopt), and stay filled when a skin goes off: nothing on screen may
  // look for one skin's art in another skin's folder, or read a color of no skin.
  property var held: ({ pack: null, home: "" })
  readonly property var pack: held.pack
  readonly property string home: held.home
  property bool adopting: false
  readonly property string themeName: themeFile.text.trim()
  readonly property var themes: pack && pack.themes || ({})
  readonly property string linkedMode: known(themeName !== "*" ? themes[themeName] : "")
  readonly property string ownMode: known(pack && pack.defaultMode) || known(themes["*"])
    || (explicitPick && linkedMode === "" ? known("a") : "")
  // The skin's own look is showing, whatever the desktop theme is.
  readonly property bool independent: linkedMode === "" && ownMode !== ""
  readonly property bool canToggleMode: !!found && independent && known("a") !== "" && known("b") !== ""
  readonly property bool keyFontReady: !pack || !pack.keyFontFile || keyFont.status === FontLoader.Ready
  readonly property string wantedMode: regular.status !== FontLoader.Ready || bold.status !== FontLoader.Ready || !keyFontReady
    ? "" : !independent ? linkedMode : !stateRead ? ""
    : canToggleMode && known(chosen[packId]) || ownMode

  // `mode` follows wantedMode, unless an open window asks to hold it for a
  // moment to take a picture of the old look first (see holdFor).
  property string mode: ""
  // From one .wsz skin to the next the player stays on: they have the same parts, and taking it
  // all down and up again in between takes most of the time a change needs.
  property bool crossing: false
  readonly property bool kin: !crossing && !!pack && pack.wszDeck === true && !!found && found.wszDeck === true
  readonly property bool on: mode !== "" && !!pack && !!found && (home === directory && !adopting || kin)
  // Still filled in while off, so a face on its way out has colors to read.
  readonly property var p: pack ? pack.palettes[mode] || pack.palettes.a || ({}) : ({})
  // The colors of the last .wsz skin. Its windows keep them for the moment it takes to put
  // them away when a skin of another kind comes, instead of asking that one for theirs.
  property var worn: ({})
  onPChanged: if (pack && pack.wszDeck === true) worn = p
  function wornArt(name) { return pack && pack.wszDeck === true ? mode + "-" + name : "" }
  readonly property string family: on ? String(pack.font) : ""
  readonly property string keyFamily: on && pack.keyFontFile && keyFont.status === FontLoader.Ready ? (keyFont.name || String(pack.keyFont || "")) : ""

  // One art pixel: a whole number of screen pixels, larger with larger text.
  // Screens only report whole numbers, so the player's windows set their true
  // scale here (1.6 on a laptop, say); without it the pixels come out uneven.
  property real dpr: Quickshell.screens.length
    ? Math.max(1, Quickshell.screens[0].devicePixelRatio) : 1
  // The true scale of each screen a window has been on, and the size the player's own window was
  // given last: the next window can then be drawn right from its first frame.
  property var scales: ({})
  property var tileSize: null
  function learnScale(screen, scale) {
    if (!screen || !(scale > 0) || scales[screen] === scale) return
    var next = ({})
    for (var one in scales) next[one] = scales[one]
    next[screen] = scale
    scales = next
  }
  readonly property real u: Math.max(1, Math.round(dpr * Commons.Style.fontScale)) / dpr
  readonly property int plainRenderType: probe.renderType

  // A skin is drawn in whole pixels unless it says `smooth: true`. Then its art has
  // `artScale` picture pixels to a unit and is scaled with smoothing, corners may be
  // round (`radius`, `slices`), and `typeScale` gives text sizes of their own.
  readonly property bool smooth: on && pack.smooth === true
  // A skin cut from old pixel art says how many units one picture pixel takes (`pixel`,
  // 1.5 say). It comes out as a whole number of screen pixels, the largest that takes no
  // more room than that, and nothing is smoothed. Its slices and handles count in picture pixels.
  readonly property bool crisp: smooth && pack.pixel > 0
  readonly property bool wszDeck: crisp && pack.wszDeck === true
  readonly property bool soft: smooth && !crisp
  readonly property int artScale: smooth && !crisp ? Math.max(1, Math.round(pack.artScale || 1)) : 1
  readonly property real artUnit: crisp ? Math.max(1, Math.floor(u * dpr * pack.pixel + 0.01)) / dpr : u / artScale
  // Whole-pixel scale for the docked 275x116 WinampDeck in the main player (2 physical px/art px on Air 1.6x and Mac Pro 2x).
  readonly property real deckUnit: crisp ? Math.max(1, Math.floor(u * dpr * 1.25 + 0.01)) / dpr : u
  readonly property real radius: smooth ? (pack.radius || 0) * u : 0
  // The slider's handle, which the pointer and the moves line up with.
  readonly property real grip: (smooth && pack.grip || 12) * (crisp ? artUnit : u)
  // The seek bar's handle can be wider than the level's (`seekGrip`).
  readonly property real seekGrip: smooth && pack.seekGrip ? pack.seekGrip * (crisp ? artUnit : u) : grip
  // On a bar too short for it, a pixel skin's wide handle gives up its middle.
  function gripOn(width) { return crisp ? Math.min(seekGrip, Math.max(10, Math.floor(width * 0.35 / artUnit)) * artUnit) : seekGrip }
  function slice(name, usual) { return smooth && pack.slices && pack.slices[name] || usual }
  // Outlines and tints are pill-shaped on a smooth skin, unless it draws its controls
  // with a corner of its own (`corner`).
  function corner(usual) { return !smooth ? 0 : pack.corner !== undefined ? pack.corner * u : usual }
  // Such a skin also rules its lines on the edge itself, never around it.
  readonly property bool edged: smooth && pack.corner !== undefined
  function has(name) { return smooth && !!pack.slices && pack.slices[name] !== undefined }
  // How the controls themselves answer the pointer (`moveset.feel`). Without it they
  // stay as they were. "spring-gloss" lifts and lights what is pointed at, squashes
  // what is pressed and zooms a page in as it opens; Calm keeps only the light.
  readonly property string feel: on && pack.moveset && pack.moveset.feel ? String(pack.moveset.feel) : ""
  readonly property bool springy: feel === "spring-gloss"
  readonly property bool springs: springy && motion
  // "mechanical" gives a key a drawn edge under the pointer (art `keyover`, `goover`)
  // and a pressed face that sits one unit lower (`keydown`, `godown`). It snaps:
  // nothing swells or springs. Calm keeps the faces and drops the travel.
  readonly property bool mechanical: feel === "mechanical"
  // A set of moves can leave a moment out (`moveset.events`, "none"). What it is
  // about then happens at once, as it does under Calm.
  function skips(event) {
    return on && !!pack.moveset && !!pack.moveset.events && pack.moveset.events[event] === "none"
  }
  // Covers are square unless a skin says `artShape: "disc"` (skin/DiscArt.qml).
  readonly property bool discs: smooth && pack.artShape === "disc"
  // Every song stands on a tile of its own (`frames.row`, `rowNow` and `rowOn`).
  readonly property bool tiles: smooth && !!pack.frames && !!pack.frames.row
  // Day is "a" and night is "b", unless the skin starts at night.
  readonly property bool night: on && mode === (pack.nightMode === "a" ? "a" : "b")

  // Moves run unless the desktop asks for less motion or Calm is on.
  readonly property string statePath: (Quickshell.env("XDG_STATE_HOME")
    || Quickshell.env("HOME") + "/.local/state") + "/omamp/skin.json"
  property bool calm: false
  // Which look was picked in each skin that has its own switch: { skin: mode }.
  property var chosen: ({})
  property bool stateRead: false
  readonly property string packId: pack ? String(pack.id || pack.name || "skin") : ""
  // The keyboard is steering, so its place needs a mark.
  property bool keys: false
  readonly property bool motion: on && !calm && !Commons.Style.reduceMotion
  // --- skins cut from a .wsz: the player as separate Winamp windows -------------
  // "floating": windows of their own on the desktop. "tiled": all of them in one window.
  property string winampMode: "floating"
  // "double", "normal", or "auto": the larger one that fits the screen.
  property string winampScale: "auto"
  property bool winampShowArt: true
  property bool winampShowPl: true
  property bool winampShowEq: false
  property bool winampShadeMain: false
  property bool winampShadeArt: false
  property bool winampShadePl: false
  property bool winampShadeEq: false
  property bool winampShadeMini: false
  // The wide window for lyrics and visualizers: the picture it shows, and the visualizer behind the
  // words in "lyrics-vis" (the one picked last).
  // The skin's own mouse pointers.
  property bool winampCustomCursors: true
  property bool winampShowStage: false
  property bool winampShadeStage: false
  // "lyrics", "lyrics-vis" (karaoke over a visualizer) or "vis"; and which visualizer.
  property string winampStageMode: "lyrics"
  property string winampStageVis: "milkdrop"
  readonly property string visualizersRoot: Quickshell.env("OMAMP_VISUALIZERS_DIR")
    || Quickshell.env("OMARCHY_SPOTIFY_VISUALIZERS_DIR")
    || (Quickshell.env("HOME") + "/.local/share/omamp/visualizers")
  readonly property var builtinVisualizers: [
    { id: "milkdrop", name: "MILKDROP", style: 0, order: 10, builtin: true },
    { id: "horizon",  name: "HORIZON",  style: 1, order: 20, builtin: true },
    { id: "spectrum", name: "SPECTRUM", style: 2, order: 30, builtin: true },
    { id: "wire",     name: "3D WIRE",  style: 3, order: 40, builtin: true },
    { id: "scope",    name: "SCOPE",    style: 4, order: 50, builtin: true },
    { id: "rain",     name: "RAIN",     style: 5, order: 60, builtin: true }
  ]
  readonly property var winampVisualizerCatalog: {
    var out = [], byId = ({})
    builtinVisualizers.forEach(function(v) { byId[v.id] = v; out.push(v) })
    var doc = null
    if (vizIndexFile.text) { try { doc = JSON.parse(vizIndexFile.text) } catch (e) { doc = null } }
    var items = doc && Array.isArray(doc.visualizers) ? doc.visualizers : []
    items.forEach(function(raw, idx) {
      if (!raw || typeof raw !== "object") return
      var id = String(raw.id || "").trim()
      var qsb = String(raw.qsb || "").trim()
      if (!/^[a-z0-9][a-z0-9_-]{0,31}$/.test(id)) return
      if (!qsb || qsb.indexOf("/") >= 0 || qsb.indexOf("\\") >= 0 || qsb.indexOf("..") >= 0 || !/\.frag\.qsb$/i.test(qsb)) return
      if (byId[id]) return
      var style = Number(raw.style)
      var order = Number(raw.order)
      var entry = {
        id: id,
        name: String(raw.name || id.toUpperCase()).slice(0, 24),
        style: isFinite(style) ? Math.max(0, Math.min(5, Math.floor(style))) : 0,
        order: isFinite(order) ? order : 100 + idx,
        builtin: false,
        url: "file://" + visualizersRoot + "/" + qsb
      }
      byId[id] = entry
      out.push(entry)
    })
    out.sort(function(a, b) { return a.order !== b.order ? a.order - b.order : a.id.localeCompare(b.id) })
    return out
  }
  readonly property var winampVisuals: winampVisualizerCatalog.map(function(v) { return v.id })
  // The equalizer as it was left: -1 to 1 for the preamp and each of the ten bands. It is a
  // picture of one; the sound does not go through here.
  property bool winampEqOn: true
  property bool winampEqAuto: false
  property real winampEqPreamp: 0
  property var winampEqBands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  property string winampEqPreset: "Flat"
  // Where the windows stand: { unit, main: [x, y], art: [x, y], pl: [x, y, w, h], eq: [x, y],
  // stage: [x, y, w, h] }, or null for the usual tower. `eq` and `stage` are missing in places kept
  // before there was one.
  property var winampPlaces: null
  readonly property var winampKeys: ["winampMode", "winampScale", "winampShowArt", "winampShowPl", "winampShowEq", "winampShadeEq",
    "winampCustomCursors", "winampShowStage", "winampShadeStage", "winampStageMode", "winampStageVis",
    "winampEqOn", "winampEqAuto", "winampEqPreamp", "winampEqBands", "winampEqPreset",
    "winampShadeMain", "winampShadeArt", "winampShadePl", "winampShadeMini", "winampPlaces"]
  readonly property var winampUsual: ({ winampMode: "floating", winampScale: "auto", winampShowArt: true, winampShowPl: true, winampShowEq: false, winampShadeEq: false,
    winampCustomCursors: true, winampShowStage: false, winampShadeStage: false, winampStageMode: "lyrics", winampStageVis: "milkdrop",
    winampEqOn: true, winampEqAuto: false, winampEqPreamp: 0, winampEqBands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], winampEqPreset: "Flat",
    winampShadeMain: false, winampShadeArt: false, winampShadePl: false, winampShadeMini: false, winampPlaces: null })
  function setWinamp(values) {
    var changed = false
    for (var key in values) if (winampKeys.indexOf(key) >= 0 && root[key] !== values[key]) {
      root[key] = values[key]
      changed = true
    }
    // Dragging and resizing report often; one write is enough.
    if (changed) winampSave.restart()
  }
  Timer { id: winampSave; interval: 250; onTriggered: root.saveState() }
  function loadWinamp(saved) {
    var source = saved && typeof saved === "object" ? saved : ({})
    winampMode = source.winampMode === "tiled" ? "tiled" : "floating"
    winampScale = ["double", "normal"].indexOf(source.winampScale) >= 0 ? source.winampScale : "auto"
    winampShowArt = source.winampShowArt !== false
    winampShowPl = source.winampShowPl !== false
    winampShadeMain = source.winampShadeMain === true
    winampShadeArt = source.winampShadeArt === true
    winampShadePl = source.winampShadePl === true
    winampShadeMini = source.winampShadeMini === true
    winampShowEq = source.winampShowEq === true
    winampShadeEq = source.winampShadeEq === true
    winampCustomCursors = source.winampCustomCursors !== false
    winampShowStage = source.winampShowStage === true
    winampShadeStage = source.winampShadeStage === true
    // Kept by the version before: a visualizer was a mode of its own, and three had other names.
    function visual(name, allowCustom) {
      var now = ({ wave: "scope", plasma: "milkdrop", tunnel: "horizon" })[name] || name
      if (typeof now !== "string") return ""
      if (winampVisuals.indexOf(now) >= 0) return now
      return allowCustom && /^[a-z0-9][a-z0-9_-]{0,31}$/.test(now) && ["lyrics", "lyrics-vis", "vis"].indexOf(now) < 0 ? now : ""
    }
    var alone = visual(source.winampStageMode, false)
    winampStageMode = alone ? "vis" : ["lyrics-vis", "vis"].indexOf(source.winampStageMode) >= 0 ? source.winampStageMode : "lyrics"
    winampStageVis = alone || visual(source.winampStageVis, true) || "milkdrop"
    winampEqOn = source.winampEqOn !== false
    winampEqAuto = source.winampEqAuto === true
    function level(n) { return typeof n === "number" && isFinite(n) ? Math.max(-1, Math.min(1, n)) : 0 }
    var bands = source.winampEqBands, whole = Array.isArray(bands) && bands.length === 10
    winampEqPreamp = level(source.winampEqPreamp)
    winampEqBands = whole ? bands.map(level) : winampUsual.winampEqBands
    winampEqPreset = whole && typeof source.winampEqPreset === "string" ? source.winampEqPreset.slice(0, 32) : "Flat"
    winampPlaces = goodPlaces(source.winampPlaces)
  }
  function goodPlaces(value) {
    if (!value || typeof value !== "object" || !(value.unit > 0)) return null
    function numbers(list, count) {
      return Array.isArray(list) && list.length === count
        && list.every(function(n) { return typeof n === "number" && isFinite(n) })
    }
    return numbers(value.main, 2) && numbers(value.art, 2) && numbers(value.pl, 4)
      && (value.eq === undefined || numbers(value.eq, 2)) && (value.stage === undefined || numbers(value.stage, 4)) ? value : null
  }
  // One picture pixel of those windows: a whole number of screen pixels.
  function winampUnit(width, height, tiled) {
    var large = Math.max(1, Math.round(2 * dpr - 0.25)), small = Math.max(1, large - 1)
    if (winampScale === "normal") return small / dpr
    if (winampScale === "double" && !tiled) return large / dpr
    var v = large / dpr
    var fits = tiled ? width >= 370 * v : width >= 275 * v + 24 && height >= 232 * v + 368
    return (fits ? large : small) / dpr
  }
  // Words and rows in them, on whole screen pixels.
  readonly property real winampText: Math.max(1, Math.round(4 * dpr * Commons.Style.fontScale)) / 4 / dpr
  function wpx(n) { return Math.round(n * winampText * dpr) / dpr }
  function wfont(n) { return Math.max(9, Math.round(n * Commons.Style.fontScale)) }

  // --- taking in a .wsz file ----------------------------------------------------
  signal wszImportStatus(bool ok, string slug, string message)
  property string wszNote: ""
  property bool wszNoteOk: true
  readonly property bool wszImporting: wszImporter.running
  readonly property bool wszPicking: wszPicker.running
  readonly property string wszScript: decodeURIComponent(String(Qt.resolvedUrl("../scripts/import-wsz.py")).replace(/^file:\/\//, ""))
  readonly property string bundledSkin: decodeURIComponent(String(Qt.resolvedUrl("../assets/omamp-classic.wsz")).replace(/^file:\/\//, ""))
  property bool defaultBootstrapped: false
  property var wszWaiting: []
  function localPath(fileUrl) {
    var value = String(fileUrl || "").trim()
    if (/^file:/i.test(value)) {
      value = value.replace(/^file:(\/\/(localhost)?)?(?=\/)/i, "")
      try { value = decodeURIComponent(value) } catch (error) { }
    }
    return value
  }
  function wszReport(ok, slug, message) {
    wszNote = message
    wszNoteOk = ok
    wszNoteEnd.restart()
    wszImportStatus(ok, slug, message)
  }
  function importWsz(fileUrl) {
    if (envDirectory !== "") { wszReport(false, "", "This player was started with one fixed skin."); return }
    var path = localPath(fileUrl)
    if (/^[a-z][a-z0-9+.-]+:/i.test(path)) {
      wszReport(false, "", "That is a link. Download the skin first, then drop the file.")
      return
    }
    if (path[0] !== "/") { wszReport(false, "", "That is not a file on this computer."); return }
    if (wszImporter.running) { wszWaiting = wszWaiting.concat([path]).slice(-8); return }
    wszNote = "Reading " + path.split("/").pop() + "…"
    wszNoteOk = true
    wszImporter.command = ["python3", "-I", wszScript, path, "--root", skinsRoot]
    wszImporter.running = true
  }
  function pickWsz() {
    if (!wszPicker.running && envDirectory === "") wszPicker.running = true
  }
  Timer { id: wszNoteEnd; interval: 9000; onTriggered: root.wszNote = "" }
  Process {
    id: wszImporter
    stdout: StdioCollector { id: wszOut }
    onExited: function(code) {
      var answer = null
      try { answer = JSON.parse(String(wszOut.text).trim().split("\n").pop()) } catch (error) { }
      if (answer && answer.ok === true && answer.slug) {
        root.refreshSkins()
        root.selectSkin(String(answer.slug))
        root.wszReport(true, String(answer.slug), String(answer.message || answer.name))
      } else root.wszReport(false, "", String(answer && answer.message || "That skin could not be read."))
      if (root.wszWaiting.length) {
        var next = root.wszWaiting[0]
        root.wszWaiting = root.wszWaiting.slice(1)
        Qt.callLater(function() { root.importWsz(next) })
      }
    }
  }
  Process {
    id: wszPicker
    command: ["sh", "-c", "if command -v zenity >/dev/null 2>&1; then exec zenity --file-selection --title='Choose a Winamp skin' --file-filter='Winamp Skins | *.wsz *.WSZ *.zip *.ZIP'; "
      + "elif command -v kdialog >/dev/null 2>&1; then exec kdialog --title 'Choose a Winamp skin' --getopenfilename \"$HOME\" '*.wsz *.WSZ *.zip *.ZIP'; else exit 127; fi"]
    stdout: StdioCollector { id: wszPicked }
    onExited: function(code) {
      var path = String(wszPicked.text).replace(/\n+$/, "")
      if (code === 127) root.wszReport(false, "", "No file chooser is installed. Drop the .wsz file here instead.")
      else if (code === 0 && path) root.importWsz(path)
    }
  }

  function setCalm(value) {
    calm = value === true
    saveState()
  }
  function selectSkin(slug) {
    if (envDirectory !== "") return
    var next = String(slug || "none")
    if (activeSkin === next) return
    activeSkin = next
    saveState()
  }
  property bool scanAgain: false
  function refreshSkins() {
    if (envDirectory !== "") return
    if (skinScanner.running) { scanAgain = true; return }
    skinScanner.running = true
  }
  function toggleMode() {
    if (!canToggleMode || !stateRead) return
    var next = {}
    for (var key in chosen) next[key] = chosen[key]
    next[packId] = wantedMode === "b" ? "a" : "b"
    chosen = next
    saveState()
  }
  function saveState() {
    // Writing drops a read that is still under way, so stop waiting for it.
    stateRead = true
    var payload = { calm: calm, modes: chosen }
    if (activeSkin !== "") payload.skin = activeSkin
    for (var i = 0; i < winampKeys.length; i++) {
      var key = winampKeys[i], value = root[key]
      if (JSON.stringify(value) !== JSON.stringify(winampUsual[key])) payload[key] = value
    }
    stateFile.setText(JSON.stringify(payload) + "\n")
  }
  function known(name) {
    return pack && name && pack.palettes[name] ? String(name) : ""
  }

  signal aboutToChange(string from, string to)
  property var holders: []

  function hold(who) { if (holders.indexOf(who) < 0) holders = holders.concat([who]) }
  function release(who) {
    holders = holders.filter(function(h) { return h !== who })
    if (!holders.length) mode = wantedMode
  }

  function parse(text) {
    if (!text) return null
    try {
      var value = JSON.parse(text)
      return value && value.schema === 1 && value.palettes ? value : null
    } catch (error) {
      console.warn("Spotify skin ignored:", error)
      return null
    }
  }
  // These read `held` itself, never its two halves: on a change from one .wsz skin to another
  // those follow one after the other, and a name of one would be looked for in the other's folder.
  function art(name) { return on && name && name[0] !== "-" ? "file://" + held.home + "/art/" + name + ".png" : "" }
  // Art that has a day and a night version.
  function modeArt(name) {
    if (wszDeck && (name === "title-stage" && held.pack.stageTitle !== true || (name === "title-now" || name === "title-cover") && !held.pack.titles)) return ""
    return art(mode + "-" + name)
  }
  // The equalizer's own art. A skin taken in before the player had one lacks it, and
  // shows the stock window until its file is dropped again.
  readonly property bool eqOwn: !!pack && pack.eq === true
  function eqArt(name) {
    return !wszDeck || !name ? "" : held.pack.eq === true ? modeArt(name) : "file://" + skinsRoot + "/omamp-classic/art/a-" + name + ".png"
  }
  // The pointers the skin brings: name: [x and y of the pixel that points, width, height] and,
  // for one that moves, [frame, milliseconds] for each step.
  readonly property var cursors: wszDeck && pack.cursors ? pack.cursors : ({})
  readonly property bool customCursorOn: wszDeck && winampCustomCursors && Object.keys(cursors).length > 0
  // What stands in for a pointer the skin left out.
  readonly property var cursorNext: ({ titlebar: "normal", close: "winbut", min: "winbut", winbut: "normal", mainmenu: "normal", songname: "normal", posbar: "normal", volbal: "posbar",
    wsnormal: "normal", wsclose: "close", wsmin: "min", wswinbut: "winbut", wsposbar: "posbar",
    eqnormal: "normal", eqtitle: "titlebar", eqclose: "close", eqslid: "eqnormal",
    pnormal: "normal", ptbar: "titlebar", pclose: "close", pwinbut: "winbut", psize: "pnormal", pvscroll: "pnormal", pwsnorm: "pnormal", pwssize: "pwsnorm" })
  function cursorSpec(role) {
    for (var name = role; name; name = cursorNext[name]) {
      var spec = wszDeck && held.pack.cursors ? held.pack.cursors[name] : null
      if (Array.isArray(spec) && spec.length >= 4) { spec = spec.slice(); spec.art = art("c-" + name); return spec }
    }
    return null
  }
  // How one kind of surface is drawn: { art, slice: [top, right, bottom, left],
  // tile, fill }. Every surface has its own entry, so no single frame ends up on
  // everything; one the skin leaves out borrows "menu".
  function frame(name) {
    var all = pack && pack.frames || {}
    return all[name] || all.menu || { art: "", slice: [6, 6, 6, 6] }
  }
  // The window's own casing. `head` is extra room at the top for taller art.
  readonly property var tray: pack && pack.frames && pack.frames.tray || ({ slice: [12, 12, 12, 12] })
  readonly property int head: on ? tray.head || 0 : 0
  // Extra parts a skin may draw: `frames.rowAlt` for every other song, `frames.section`
  // behind a sidebar heading, `tray.mark` for its own mark beside the page's title.
  function drawn(name) { return smooth && !!pack.frames && !!pack.frames[name] }
  // A color a skin may name for one place only, such as words that stand on bare metal.
  function tone(name, usual) { return on && p[name] ? p[name] : usual }
  // A sign of its own for one place (`signs`), where the usual one means something else elsewhere.
  function sign(name, usual) { return on && pack.signs && pack.signs[name] ? String(pack.signs[name]) : usual }
  // The player's keys as one tight bank of equal height (`bank`: size, cap, play, toggle, gap, part, pad).
  readonly property var bank: smooth && pack.bank ? pack.bank : null
  function px(n) { return Math.round(n) * u }
  // The player's keys can be whole pictures, sign and all (`keys`: { play: [width, height], … } in
  // picture pixels; art `t-play`, `t-play-down`, `t-shuffle-on`, …). Nothing is drawn over them.
  function keyArt(name) { return crisp && pack.keys && name && pack.keys[name] ? pack.keys[name] : null }

  property string appliedDirectory: ""
  onFoundChanged: adopt()
  function adopt() {
    if (!found || found === pack && home === directory) return
    if (home === directory) { held = { pack: found, home: home }; return }
    crossing = !(pack && pack.wszDeck === true && found.wszDeck === true)
    adopting = true
    holders = []
    holdLimit.stop()
    held = { pack: found, home: directory }
    appliedDirectory = directory
    mode = wantedMode
    adopting = false
    crossing = false
  }
  onWantedModeChanged: settle.restart()
  onThemeNameChanged: settle.restart()
  onDirectoryChanged: {
    settle.restart()
    // Two folders can hold the same text, and then `found` does not change.
    Qt.callLater(adopt)
  }

  Component.onCompleted: refreshSkins()

  // theme.name is truncated and then written, so wait for the write to finish.
  Timer {
    id: settle
    interval: 1
    onTriggered: {
      if (root.themeName === "" && root.on && !root.ownMode) return
      if (root.directory !== root.appliedDirectory) {
        root.holders = []
        holdLimit.stop()
        root.appliedDirectory = root.directory
        root.mode = root.wantedMode
        return
      }
      if (root.wantedMode === root.mode) return
      root.aboutToChange(root.mode, root.wantedMode)
      if (!root.holders.length) root.mode = root.wantedMode
      else holdLimit.restart()
    }
  }
  Timer {
    id: holdLimit
    interval: 200
    onTriggered: { root.holders = []; root.mode = root.wantedMode }
  }

  Process {
    id: skinScanner
    onExited: if (root.scanAgain) {
      root.scanAgain = false
      Qt.callLater(root.refreshSkins)
    }
    command: [
      "python3", "-c",
      "import json, os, sys, urllib.parse\n"
      + "root = sys.argv[1]\n"
      + "def_path = os.path.join(root, 'omamp-classic')\n"
      + "def_slug = os.path.basename(os.path.realpath(def_path)) if os.path.exists(def_path) else 'none'\n"
      + "out = []\n"
      + "entries = sorted(os.listdir(root)) if os.path.isdir(root) else []\n"
      + "for e in entries:\n"
      + "  p = os.path.join(root, e)\n"
      + "  if e[0] == '.' or os.path.islink(p) or not os.path.isdir(p): continue\n"
      + "  sj = os.path.join(p, 'skin.json')\n"
      + "  if not os.path.isfile(sj): continue\n"
      + "  try:\n"
      + "    d = json.load(open(sj))\n"
      + "    if d.get('schema') == 1 and d.get('palettes'):\n"
      + "      pic = os.path.join(p, 'preview.png')\n"
      + "      out.append({'slug': e, 'name': str(d.get('name') or e), 'wszDeck': d.get('wszDeck') is True,\n"
      + "        'preview': 'file://' + urllib.parse.quote(pic) if os.path.isfile(pic) else ''})\n"
      + "  except Exception: pass\n"
      + "out.sort(key=lambda x: x['name'].lower())\n"
      + "print(json.dumps({'defaultSlug': def_slug, 'skins': out}, ensure_ascii=False))\n",
      root.skinsRoot
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var parsed = JSON.parse(text.trim())
          if (parsed && Array.isArray(parsed.skins)) {
            root.defaultSlug = parsed.defaultSlug || "omamp-classic"
            root.availableSkins = parsed.skins
            if (parsed.defaultSlug === "none" && root.envDirectory === "" && !root.defaultBootstrapped && !defaultSeeder.running) {
              root.defaultBootstrapped = true
              defaultSeeder.command = ["python3", "-I", root.wszScript, root.bundledSkin, "--root", root.skinsRoot, "--id", "omamp-classic", "--name", "omAmp Classic"]
              defaultSeeder.running = true
            }
          }
        } catch (error) { }
      }
    }
  }
  Process {
    id: defaultSeeder
    onExited: function(code) {
      if (code === 0) {
        root.refreshSkins()
        packFile.reread()
      }
    }
  }

  FileView {
    id: stateFile
    path: root.statePath
    printErrors: false
    onLoaded: {
      var saved = null
      try { saved = JSON.parse(text()) } catch (error) { }
      root.calm = !!saved && saved.calm === true
      root.chosen = saved && saved.modes && typeof saved.modes === "object" ? saved.modes : ({})
      root.activeSkin = saved && typeof saved.skin === "string" ? saved.skin : ""
      root.loadWinamp(saved)
      root.stateRead = true
    }
    onLoadFailed: root.stateRead = true
  }
  Commons.WatchedFile { id: packFile; path: root.directory !== "" ? root.directory + "/skin.json" : "" }
  Commons.WatchedFile { id: vizIndexFile; path: root.visualizersRoot + "/index.json" }
  Commons.WatchedFile {
    id: themeFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
  }
  // The shell gets its new colors after theme.name is written; look again then.
  Connections {
    target: Commons.Color
    function onBackgroundChanged() { themeFile.reread() }
  }
  // Never an empty name: FontLoader would go and fetch it, and call the next font broken.
  component Face: FontLoader {
    property string want: ""
    onWantChanged: if (want !== "") source = want
  }
  function fontAt(held, file) { return held.pack && file ? "file://" + held.home + "/" + file : "" }
  Face { id: regular; want: root.fontAt(root.held, root.held.pack && root.held.pack.fonts[0]) }
  Face { id: bold; want: root.fontAt(root.held, root.held.pack && root.held.pack.fonts[1]) }
  Face { id: keyFont; want: root.fontAt(root.held, root.held.pack && root.held.pack.keyFontFile) }
  Text { id: probe; visible: false }
}
