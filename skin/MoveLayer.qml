import QtQuick
import QtQuick.Effects
import "Moves.js" as Moves
import "MovesWinamp.js" as Winamp

// Draws the skin's moves over the player. It takes no pointer or keyboard
// input, runs only while a move is on screen, and never holds a command back:
// callers send the command first and then tell this layer about it.
Item {
  id: root

  // Name -> Item, for "list", "playing", "volume", "refresh", "sort", "sleep" and "player".
  property var place: function(name) { return null }
  property bool mini: false
  // What to photograph for a theme change; it must not contain this layer.
  property Item stage: null
  property bool shown: true
  readonly property bool ready: shown && Skin.motion && width > 0 && height > 0
  readonly property bool busy: ticker.running
  readonly property real cell: 2 * Skin.u
  property int shake: 0
  property real frameCost: 0

  function has(name) { return engine.on(name) }

  // A skin picks how it moves with `moveset.profile` in its skin.json. A set only
  // lists the moves it does its own way; the rest are the default ones.
  readonly property string profile: Skin.pack && Skin.pack.moveset && Skin.pack.moveset.profile
    ? String(Skin.pack.moveset.profile) : "default"
  readonly property var own: profile === "winamp" ? Winamp.moves : ({})
  // Smooth shapes drawn at screen scale instead of pixel cells.
  readonly property bool shapes: profile === "winamp"
  // The moments a skin can leave out, by the names it uses in `moveset.events`.
  readonly property var events: ({ pulse: "playPause", charm: "like", tide: "volume", beam: "remove", comeBack: "undo",
    lift: "sort", decoy: "loading", snooze: "sleep", slash: "theme", daybreak: "theme" })
  function skips(name) { return Skin.skips(events[name]) }
  onProfileChanged: clear()
  function play(name, args) {
    if (own[name]) own[name].apply(null, [engine].concat(args))
    else engine[name].apply(engine, args)
  }

  property var engine: Moves.create({
    profile: function() { return root.profile },
    mode: function() { return Skin.mode },
    rect: function(name) { return root.cells(name === "key" ? root.keyItem : root.place(name)) },
    // How far the handle's center stops short of either end of the slider.
    grip: function() { return Skin.grip / 2 / root.cell },
    list: function() { return root.cells(root.place("list")) },
    // Where the first row on screen starts, and from one row to the next.
    rows: function() {
      var list = root.place("list"), at = root.cells(list), step = 52 * Skin.u / root.cell
      if (!at) return null
      var gone = list.contentY === undefined ? 0 : (list.contentY - (list.originY || 0)) / root.cell
      return { y: at.y - (gone > 0 ? gone % step : 0), step: step, h: 50 * Skin.u / root.cell }
    },
    mini: function() { return root.mini },
    family: function() { return Skin.family },
    // What a set may write on a menu it opens (`moveset.title`).
    title: function() { return Skin.pack && Skin.pack.moveset && Skin.pack.moveset.title || "" },
    pal: function() { return root.colors },
    // The skin's own emblem (art `emblem`) over the middle of the player.
    emblem: function(size, strength) { root.emblemSize = size; root.emblemLight = strength },
    volume: function() {
      var slider = root.place("volume")
      return slider ? { value: slider.shownProgress, dragging: slider.dragging } : null
    }
  })
  readonly property var colors: Skin.on ? Moves.palette(Skin.p.fx) : ({})

  function cells(item) {
    if (!item || !item.visible || item.width <= 0) return null
    var p = item.mapToItem(root, 0, 0)
    return { x: Math.round(p.x / cell), y: Math.round(p.y / cell),
      w: Math.round(item.width / cell), h: Math.round(item.height / cell) }
  }
  function start(run, name) {
    if (!ready || name && skips(name)) return false
    engine.size(Math.ceil(width / cell), Math.ceil(height / cell))
    run()
    ticker.running = true
    return true
  }

  function pulse(key, on) {
    keyItem = key
    start(function() { root.play("pulse", ["key", on]) }, "pulse")
  }
  property Item keyItem: null
  function charm(button, row, textWidth, on) {
    var b = cells(button)
    if (b) start(function() {
      var r = cells(row)
      root.play("charm", [b, r, textWidth / cell, on, !!r])
    }, "charm")
  }
  function tide(from) { start(function() { root.play("tide", [from, root.mini]) }, "tide") }
  function decoy() {
    if (place("list")) start(function() {
      root.play("decoy", [function(fade) { return fade >= 1 ? root.cover : root.coverThin }])
    }, "decoy")
  }
  readonly property color cover: Skin.on && Skin.p.fx ? Skin.p.fx.cover : "transparent"
  readonly property color coverThin: Qt.rgba(cover.r, cover.g, cover.b, 0.5)
  function lift(rows, rowHeight) { return start(function() { root.play("lift", [rows, rowHeight / cell]) }, "lift") }
  function beam(sceneX, copy, close, seed) {
    var x = mapFromItem(null, sceneX, 0).x
    return start(function() { root.play("beam", [Math.round(x / cell), copy, close, seed]) }, "beam")
  }
  function comeBack(rects, open) { return start(function() { root.play("comeBack", [rects, open]) }, "comeBack") }
  function snooze(minutes) {
    start(function() { root.play("snooze", [minutes <= 0 ? 0 : minutes < 30 ? 1 : minutes < 60 ? 2 : 3]) }, "snooze")
  }
  property real emblemSize: 0
  property real emblemLight: 0
  Image {
    z: 1
    visible: root.emblemLight > 0
    source: ""
    width: 2 * root.emblemSize * root.cell
    height: width
    anchors.centerIn: parent
    opacity: root.emblemLight
    smooth: true
  }
  function stop(name) { engine.stop(name) }
  function clear() { engine.clear(); picture.source = ""; shake = 0; emblemLight = 0 }

  onReadyChanged: if (!ready) clear()
  onWidthChanged: clear()
  onHeightChanged: clear()

  FrameAnimation {
    id: ticker
    running: false
    onTriggered: {
      var from = Date.now()
      root.engine.step(Math.min(40, frameTime * 1000))
      canvas.requestPaint()
      root.frameCost = Date.now() - from
      if (!root.engine.busy) running = false
    }
  }

  // The old look, cut open while the new one shows through from below.
  Image {
    id: picture
    width: root.stage ? root.stage.width : 0
    height: root.stage ? root.stage.height : 0
    visible: false
    cache: false
    layer.enabled: source != ""
    onStatusChanged: if (status === Image.Ready && root.pendingTo) root.openPicture()
  }
  property string pendingTo: ""
  property var shot: null
  Canvas {
    id: mask
    property var rows: null
    width: Math.ceil(root.width / root.cell)
    height: Math.ceil(root.height / root.cell)
    visible: false
    smooth: false
    layer.enabled: picture.source != ""
    layer.smooth: false
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      ctx.fillStyle = "#ffffff"
      if (!rows) { ctx.fillRect(0, 0, width, height); return }
      for (var y = 0; y < rows.length; y++) {
        var x = 0, r = rows[y]
        for (var i = 0; i < r.length; i += 1) {
          if (r[i][0] > x) ctx.fillRect(x, y, r[i][0] - x, 1)
          x = Math.max(x, r[i][1])
        }
        if (x < width) ctx.fillRect(x, y, width - x, 1)
      }
    }
  }
  MultiEffect {
    anchors.fill: picture
    visible: picture.source != "" && picture.status === Image.Ready
    source: picture
    maskEnabled: true
    maskSource: mask
    maskThresholdMin: 0.5
  }

  Connections {
    target: Skin
    function onAboutToChange(from, to) {
      if (!root.stage || !root.ready || !from || !to) return
      root.clear()
      Skin.hold(root)
      root.pendingTo = to
      var started = root.stage.grabToImage(function(result) {
        if (!root.pendingTo) return
        root.shot = result
        mask.rows = null
        mask.requestPaint()
        picture.source = result.url
      })
      if (!started) { root.pendingTo = ""; Skin.release(root) }
    }
    function onModeChanged() { root.pendingTo = "" }
  }
  function openPicture() {
    var to = pendingTo
    pendingTo = ""
    Skin.release(root)
    var reveal = function(rows) { mask.rows = rows; mask.requestPaint() }
    var done = function() { picture.source = ""; root.shot = null; root.shake = 0 }
    var ran = start(function() {
      if (to === "b") root.play("slash", [reveal, function(d) { root.shake = d * root.cell }, done])
      else root.play("daybreak", [Math.round(root.width / root.cell * 0.94), reveal, done])
    }, to === "b" ? "slash" : "daybreak")
    if (!ran) done()
  }

  Canvas {
    id: canvas
    // A canvas is drawn at the screen's scale. At 1.6, say, whole cells fall between
    // its pixels and what is behind shows through the seams. A set that covers large
    // areas asks for one canvas pixel to a cell; the default moves stay as they were.
    readonly property real fit: root.profile === "default" ? 1 : Skin.dpr
    // Shapes need a canvas as large as the window, so it only has a size while one moves.
    width: root.shapes ? (root.busy ? root.width : 1) : Math.ceil(root.width / root.cell) / fit
    height: root.shapes ? (root.busy ? root.height : 1) : Math.ceil(root.height / root.cell) / fit
    scale: root.shapes ? 1 : root.cell * fit
    transformOrigin: Item.TopLeft
    smooth: root.shapes
    visible: Skin.on
    onPaint: {
      if (!root.engine.L) return
      var ctx = getContext("2d")
      if (root.shapes) { Winamp.paint(ctx, root.engine, root.cell, width, height); return }
      ctx.setTransform(1 / fit, 0, 0, 1 / fit, 0, 0)
      root.engine.L.paint(ctx)
    }
  }
}
