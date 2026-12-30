import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons
import "."

// The windows of a .wsz skin, loose on the desktop: MAIN, the equalizer, NOW PLAYING, the playlist
// window and, beside them, the wide one for lyrics and visualizers. They live on one see-through layer the size of the screen, and only the windows
// themselves take the pointer; everything between them belongs to the desktop. They snap
// to each other and to the edges, MAIN takes along what touches it, and what hangs under a
// window follows when that window rolls up, opens or closes.
PanelWindow {
  id: root
  property var model: null
  property bool shown: false
  // The edge the desktop's own bar stands at; the windows keep off it.
  property string barSide: "top"
  function inset(side) { return barSide !== side ? 0 : side === "top" || side === "bottom" ? Commons.Style.bar.sizeHorizontal : Commons.Style.bar.sizeVertical }

  visible: shown
  color: "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "omamp-winamp"
  // The file chooser is an ordinary window, so step behind it while it is open.
  readonly property bool aside: Skin.wszPicking || WinampLibrary.picking
  WlrLayershell.layer: aside ? WlrLayer.Bottom : WlrLayer.Top
  // Take the keyboard once when opening, then only while the pointer picks one of the windows.
  property bool primed: false
  WlrLayershell.keyboardFocus: !shown || aside ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  onBackingWindowVisibleChanged: if (backingWindowVisible) prime.restart(); else primed = false
  Timer { id: prime; interval: 150; onTriggered: { root.primed = true; keys.forceActiveFocus() } }

  readonly property bool modal: menu.shown || lyrics.visible || moving
  property bool moving: false
  readonly property bool hovered: mainHover.hovered || eqHover.hovered || artHover.hovered || lowHover.hovered || stageHover.hovered
  function onScreen(mon) {
    return !mon || !root.screen || !root.screen.name || mon === root.screen.name
  }
  function hits(px, py, mon) {
    if (!onScreen(mon)) return false
    if (!(px >= 0 && py >= 0)) return false
    if (root.modal) return px <= root.width && py <= root.height
    return open().some(function(id) {
      var b = id === "stage" && root.full
        ? { x: root.leftEdge, y: root.topEdge, w: root.rightEdge - root.leftEdge, h: root.lowEdge - root.topEdge }
        : root.box(id)
      return px >= b.x && px <= b.x + b.w && py >= b.y && py <= b.y + b.h
    })
  }
  mask: Region {
    width: root.modal ? root.width : 0
    height: root.modal ? root.height : 0
    Region { item: root.modal ? null : mainBox }
    Region { item: root.modal || !eqBox.visible ? null : eqBox }
    Region { item: root.modal || !artBox.visible ? null : artBox }
    Region { item: root.modal || !lowBox.visible ? null : lowBox }
    Region { item: root.modal || !stageBox.visible ? null : stageBox }
  }

  // Nothing is laid out for the stand-in size a window has at first, and nothing shown before it is.
  WinampReveal { id: reveal; window: root; shown: root.shown; whole: true; onSettledChanged: if (settled) root.begin(); else root.ready = false }
  readonly property real unit: Skin.winampUnit(width, height, false)
  // --- where everything stands ---------------------------------------------------
  // Worked out here and then put on the windows, so one move is one step.
  readonly property var ids: ["main", "eq", "art", "pl", "stage"]
  // The two that can be made larger, and how small they go.
  readonly property var least: ({ pl: [275 * unit, 116 * unit], stage: [Math.max(340, 200 * unit), Math.max(220, 100 * unit)] })
  readonly property bool full: !!model && model.stageFull && spots.stage.o
  property var spots: ({ main: { x: 0, y: 0, o: true, sh: false }, eq: { x: 0, y: 0, o: false, sh: false }, art: { x: 0, y: 0, o: true, sh: false }, pl: { x: 0, y: 0, w: 0, h: 0, want: 0, o: true, sh: false }, stage: { x: 0, y: 0, w: 0, h: 0, want: 0, wish: 0, o: false, sh: false } })
  property real laid: 0
  property bool ready: false
  property int above: 1
  readonly property real reach: 9
  function whole(n) { return Math.round(n * Skin.dpr) / Skin.dpr }
  function wide(id) { return least[id] ? spots[id].w : 275 * unit }
  function high(id) { return spots[id].sh ? whole(14 * unit) : least[id] ? spots[id].h : whole(116 * unit) }
  function box(id) { return { x: spots[id].x, y: spots[id].y, w: wide(id), h: high(id) } }
  function open() { return ids.filter(function(id) { return root.spots[id].o }) }
  readonly property real topEdge: inset("top")
  readonly property real lowEdge: height - inset("bottom")
  readonly property real leftEdge: inset("left")
  readonly property real rightEdge: width - inset("right")

  function near(a, b) { return Math.abs(a - b) < 1.2 }
  function overlap(a, b, c, d) { return Math.min(b, d) - Math.max(a, c) > 1 }
  function touches(a, b) {
    return (near(a.y + a.h, b.y) || near(b.y + b.h, a.y)) && overlap(a.x, a.x + a.w, b.x, b.x + b.w)
      || (near(a.x + a.w, b.x) || near(b.x + b.w, a.x)) && overlap(a.y, a.y + a.h, b.y, b.y + b.h)
  }
  function cluster(id) {
    var out = [id]
    for (var grown = true; grown;) {
      grown = false
      open().forEach(function(other) {
        if (out.indexOf(other) < 0 && out.some(function(one) { return root.touches(root.box(other), root.box(one)) })) { out.push(other); grown = true }
      })
    }
    return out
  }
  // What hangs from the lower edge of a window, and from those in turn.
  function hanging(id) {
    var out = []
    function look(one) {
      var a = root.box(one)
      root.open().forEach(function(other) {
        var b = root.box(other)
        if (other !== id && out.indexOf(other) < 0 && root.near(b.y, a.y + a.h) && root.overlap(a.x, a.x + a.w, b.x, b.x + b.w)) { out.push(other); look(other) }
      })
    }
    look(id)
    return out
  }

  function tower() {
    var room = lowEdge - topEdge, gap = Math.max(8, Math.min(24, (room - 348 * unit) / 2)), stack = 0
    ids.forEach(function(id) { if (!root.least[id] && root.spots[id].o) stack += root.high(id) })
    var pl = spots.pl
    pl.w = 275 * unit
    pl.want = whole(Math.max(116 * unit, Math.min(Math.max(260 * unit, Math.min(420, room)), room - 2 * gap - stack)))
    pl.h = pl.want
    var all = 0
    open().forEach(function(id) { if (id !== "stage") all += root.high(id) })
    var x = whole(leftEdge + Math.max(0, (rightEdge - leftEdge - 275 * unit) / 2)), y = whole(topEdge + Math.max(0, (room - all) / 2))
    ids.forEach(function(id) {
      if (id === "stage") return
      root.spots[id].x = x
      root.spots[id].y = y
      if (root.spots[id].o) y += root.high(id)
    })
    spots.stage.wish = 0
    spots.stage.docked = undefined
    beside()
  }
  // The wide window stands beside MAIN, on the right if it fits there, and is made narrower before
  // it covers anything.
  function beside() {
    var s = spots.stage, m = box("main"), right = rightEdge - m.x - m.w, left = m.x - leftEdge
    var w = Math.max(least.stage[0], s.wish || 560), h = Math.max(least.stage[1], s.wish ? s.want : 340)
    // Kept from the last time, and still at MAIN's side.
    if (s.wish > 0 && touches({ x: s.x, y: s.y, w: s.w, h: s.sh ? whole(14 * unit) : s.want }, m) && s.x >= leftEdge - 1 && s.x + s.w <= rightEdge + 1) return
    var onRight = right >= w || right >= left - 40, room = onRight ? right : left
    s.w = whole(Math.max(least.stage[0], Math.min(w, room)))
    s.want = whole(h)
    s.h = whole(Math.min(h, lowEdge - topEdge))
    s.x = whole(onRight ? Math.min(m.x + m.w, rightEdge - s.w) : Math.max(leftEdge, m.x - s.w))
    s.y = whole(m.y)
  }
  // Keeps it all on the screen. The playlist window gives way first and takes its height back later.
  function settle() {
    var pl = spots.pl, list = open()
    if (!list.length) return
    pl.w = whole(Math.max(275 * unit, Math.min(pl.w, Math.max(275 * unit, rightEdge - leftEdge))))
    if (pl.o && !pl.sh) pl.h = whole(Math.max(116 * unit, Math.min(pl.want, lowEdge - 8 - pl.y)))
    var st = spots.stage
    if (st.o) {
      st.w = whole(Math.max(least.stage[0], Math.min(st.w || 560, rightEdge - leftEdge)))
      if (!st.sh) st.h = whole(Math.max(least.stage[1], Math.min(st.want, lowEdge - st.y)))
    }
    var low = Math.max.apply(null, list.map(function(id) { return root.spots[id].y + root.high(id) }))
    if (low > lowEdge + 1) {
      var first = Math.min.apply(null, list.map(function(id) { return root.spots[id].y })), up = Math.min(low - lowEdge, first - topEdge)
      if (up > 0) list.forEach(function(id) { root.spots[id].y = root.whole(root.spots[id].y - up) })
    }
    // A window left on a screen that is gone, or on a larger one, comes back whole.
    list.forEach(function(id) {
      var s = root.spots[id]
      s.x = root.whole(Math.max(root.leftEdge + 60 - root.wide(id), Math.min(root.rightEdge - 60, s.x)))
      s.y = root.whole(Math.max(root.topEdge, Math.min(root.lowEdge - 14 * root.unit, s.y)))
    })
  }
  function put() {
    function one(item, id) {
      var b = id === "stage" && root.full ? { x: root.leftEdge, y: root.topEdge, w: root.rightEdge - root.leftEdge, h: root.lowEdge - root.topEdge } : root.box(id)
      item.x = b.x
      item.y = b.y
      item.width = b.w
      item.height = b.h
      item.visible = root.spots[id].o
    }
    one(mainBox, "main")
    one(eqBox, "eq")
    one(artBox, "art")
    one(lowBox, "pl")
    one(stageBox, "stage")
  }
  onFullChanged: { if (full) raise("stage"); put() }
  function keep() {
    var s = spots, places = { unit: unit, main: [s.main.x, s.main.y], eq: [s.eq.x, s.eq.y], art: [s.art.x, s.art.y], pl: [s.pl.x, s.pl.y, s.pl.w, s.pl.want] }
    if (s.stage.w > 0) places.stage = [s.stage.x, s.stage.y, s.stage.w, s.stage.want]
    Skin.setWinamp({ winampPlaces: places })
  }
  // A size other than the one the places were saved at: what touches MAIN keeps its place beside it.
  function rescale(from) {
    if (!(from > 0) || near(from * 1000, unit * 1000)) return
    var by = unit / from, m = spots.main, pl = spots.pl, now = unit
    ;["eq", "art", "pl"].forEach(function(id) {
      var s = root.spots[id], dx = s.x - m.x, dy = s.y - m.y
      // Where they stood in picture pixels, as long as they stood close.
      if (Math.abs(dx) <= 276 * from * 2 && dy >= -pl.want - 2 && dy <= 349 * from) { s.x = root.whole(m.x + dx * by); s.y = root.whole(m.y + dy * by) }
    })
    pl.w = whole(pl.w * by)
    // The wide window keeps its size, and the side of MAIN it stood at.
    var st = spots.stage, dx = st.x - m.x, dy = st.y - m.y
    if (st.w > 0 && dy >= -st.want - 2 && dy <= 349 * from) {
      if (near(dx + st.w, 0)) st.y = whole(m.y + dy * by)
      else if (Math.abs(dx - 275 * from) < 2) { st.x = whole(m.x + 275 * now); st.y = whole(m.y + dy * by) }
    }
  }
  function begin() {
    if (!shown || !reveal.settled) return
    var s = spots, saved = Skin.winampPlaces
    s.main.o = true
    s.eq.o = Skin.winampShowEq
    s.art.o = Skin.winampShowArt
    s.pl.o = Skin.winampShowPl
    s.stage.o = Skin.winampShowStage
    s.stage.sh = Skin.winampShadeStage
    s.main.sh = Skin.winampShadeMain
    s.eq.sh = Skin.winampShadeEq
    s.art.sh = Skin.winampShadeArt
    s.pl.sh = Skin.winampShadePl
    if (saved) {
      s.main.x = saved.main[0]; s.main.y = saved.main[1]
      if (saved.eq) { s.eq.x = saved.eq[0]; s.eq.y = saved.eq[1] }
      else s.eq.o = false
      s.art.x = saved.art[0]; s.art.y = saved.art[1]
      s.pl.x = saved.pl[0]; s.pl.y = saved.pl[1]; s.pl.w = saved.pl[2]; s.pl.h = saved.pl[3]; s.pl.want = saved.pl[3]
      if (!saved.eq) { s.eq.x = s.main.x; s.eq.y = s.main.y; s.eq.docked = undefined }
      if (saved.stage) { s.stage.x = saved.stage[0]; s.stage.y = saved.stage[1]; s.stage.w = s.stage.wish = saved.stage[2]; s.stage.h = s.stage.want = saved.stage[3] }
      rescale(saved.unit)
      // Places kept before there was an equalizer: it goes under MAIN and the rest makes room.
      if (!saved.eq && Skin.winampShowEq) setOpen("eq", true)
      if (!saved.stage && s.stage.o) beside()
    } else tower()
    laid = unit
    settle()
    put()
    ready = true
  }
  // Several changes in one go are laid out once, the most thorough way asked for.
  Timer {
    id: later
    property bool all: false
    property bool size: false
    function ask(what) { if (what === "begin") all = true; else if (what === "resize") size = true; restart() }
    interval: 0
    onTriggered: {
      var first = all, sized = size
      all = size = false
      if (first) root.begin()
      else { if (sized) root.resize(); root.catchUp() }
    }
  }
  onShownChanged: if (!shown) { ready = false; moving = false }
  onWidthChanged: later.ask("begin")
  onHeightChanged: later.ask("begin")
  onBarSideChanged: later.ask("begin")
  onUnitChanged: later.ask("resize")
  function resize() {
    if (!ready || near(laid * 1000, unit * 1000)) return
    if (!Skin.winampPlaces) { begin(); return }
    rescale(laid)
    laid = unit
    settle()
    put()
    keep()
  }

  // One window opens or closes. Closed from inside a stack, the ones below move up; opened
  // again it takes its old place back, and they make room.
  function setOpen(id, on) {
    var s = spots[id]
    if (s.o === on) return
    if (id === "stage") {
      // It stands beside the others, so they stay where they are.
      if (!on) s.docked = touches(box("stage"), box("main"))
      else if (s.docked !== false || !(s.w > 0)) beside()
      s.o = on
      if (on) raise("stage")
      return
    }
    var tall = high(id)
    if (!on) {
      var below = hanging(id)
      s.docked = below.length > 0 || open().some(function(other) { return other !== id && root.touches(root.box(other), root.box(id)) })
      s.o = false
      below.forEach(function(other) { root.spots[other].y = root.whole(root.spots[other].y - tall) })
    } else {
      // Under the last of the windows that come before it and still stand in MAIN's column.
      var column = hanging("main"), host = "main"
      ids.slice(1, ids.indexOf(id)).forEach(function(one) { if (column.indexOf(one) >= 0 && root.near(root.spots[one].x, root.spots.main.x)) host = one })
      if (s.docked !== false) {
        var under = hanging(host)
        s.x = spots[host].x
        s.y = whole(spots[host].y + high(host))
        under.forEach(function(other) { root.spots[other].y = root.whole(root.spots[other].y + tall) })
      }
      s.o = true
    }
  }
  function setShade(id, on) {
    var s = spots[id]
    if (s.sh === on) return
    var below = s.o ? hanging(id) : [], was = high(id)
    s.sh = on
    var by = high(id) - was
    below.forEach(function(other) { root.spots[other].y = root.whole(root.spots[other].y + by) })
  }
  function catchUp() {
    if (!ready) return
    var s = spots
    if (s.main.sh === Skin.winampShadeMain && s.eq.sh === Skin.winampShadeEq && s.art.sh === Skin.winampShadeArt && s.pl.sh === Skin.winampShadePl
        && s.stage.o === Skin.winampShowStage && s.stage.sh === Skin.winampShadeStage && s.eq.o === Skin.winampShowEq && s.art.o === Skin.winampShowArt && s.pl.o === Skin.winampShowPl) return
    setShade("main", Skin.winampShadeMain)
    setShade("eq", Skin.winampShadeEq)
    setShade("art", Skin.winampShadeArt)
    setShade("pl", Skin.winampShadePl)
    setOpen("eq", Skin.winampShowEq)
    setOpen("art", Skin.winampShowArt)
    setOpen("pl", Skin.winampShowPl)
    setShade("stage", Skin.winampShadeStage)
    setOpen("stage", Skin.winampShowStage)
    settle()
    put()
    keep()
  }
  Connections {
    target: Skin
    function onWinampShowEqChanged() { later.ask("catchUp") }
    function onWinampShadeEqChanged() { later.ask("catchUp") }
    function onWinampShowStageChanged() { later.ask("catchUp") }
    function onWinampShadeStageChanged() { later.ask("catchUp") }
    function onWinampShowArtChanged() { later.ask("catchUp") }
    function onWinampShowPlChanged() { later.ask("catchUp") }
    function onWinampShadeMainChanged() { later.ask("catchUp") }
    function onWinampShadeArtChanged() { later.ask("catchUp") }
    function onWinampShadePlChanged() { later.ask("catchUp") }
    function onWinampPlacesChanged() { if (Skin.winampPlaces === null) later.ask("begin") }
  }

  // --- moving ----------------------------------------------------------------------
  property var held: []
  property var from: ({})
  function lift(id) {
    keys.forceActiveFocus()
    held = id === "main" ? cluster(id) : [id]
    from = ({})
    held.forEach(function(one) { root.from[one] = { x: root.spots[one].x, y: root.spots[one].y } })
    raise(id)
  }
  function raise(id) {
    above++
    var item = id === "main" ? mainBox : id === "eq" ? eqBox : id === "art" ? artBox : id === "stage" ? stageBox : lowBox
    item.z = above
  }
  function drag(id, dx, dy) {
    var still = open().filter(function(one) { return root.held.indexOf(one) < 0 }).map(box)
    var bestX = reach + .1, bestY = reach + .1, snapX = 0, snapY = 0
    function tryX(d) { if (Math.abs(d) < Math.abs(bestX)) { bestX = d; snapX = d } }
    function tryY(d) { if (Math.abs(d) < Math.abs(bestY)) { bestY = d; snapY = d } }
    held.forEach(function(one) {
      var a = root.from[one].x + dx, b = a + root.wide(one), c = root.from[one].y + dy, d = c + root.high(one)
      tryX(root.leftEdge - a); tryX(root.rightEdge - b); tryY(root.topEdge - c); tryY(root.lowEdge - d)
      still.forEach(function(s) {
        var alongX = Math.min(b, s.x + s.w) - Math.max(a, s.x) > -root.reach, alongY = Math.min(d, s.y + s.h) - Math.max(c, s.y) > -root.reach
        if (alongY) { tryX(s.x - b); tryX(s.x + s.w - a); if (alongX) { tryX(s.x - a); tryX(s.x + s.w - b) } }
        if (alongX) { tryY(s.y - d); tryY(s.y + s.h - c); if (alongY) { tryY(s.y - c); tryY(s.y + s.h - d) } }
      })
    })
    dx += snapX
    dy += snapY
    // The title bar never leaves the screen.
    var lead = from[id], highest = Math.min.apply(null, held.map(function(one) { return root.from[one].y }))
    dx = Math.max(leftEdge + 60 - wide(id) - lead.x, Math.min(rightEdge - 60 - lead.x, dx))
    dy = Math.max(topEdge - highest, Math.min(lowEdge - 14 * unit - lead.y, dy))
    held.forEach(function(one) {
      root.spots[one].x = root.whole(root.from[one].x + dx)
      root.spots[one].y = root.whole(root.from[one].y + dy)
    })
    put()
  }
  function stretch(what, w, h) {
    var pl = spots[what], small = least[what]
    w = Math.max(small[0], Math.min(rightEdge - pl.x, w))
    h = Math.max(small[1], Math.min(lowEdge - pl.y, h))
    open().forEach(function(id) {
      if (id === what) return
      var b = root.box(id)
      ;[b.x, b.x + b.w].forEach(function(x) { if (Math.abs(pl.x + w - x) < root.reach && x - pl.x >= small[0] - 1) w = x - pl.x })
      ;[b.y, b.y + b.h].forEach(function(y) { if (Math.abs(pl.y + h - y) < root.reach && y - pl.y >= small[1] - 1) h = y - pl.y })
    })
    pl.w = pl.wish = whole(w)
    pl.h = pl.want = whole(h)
    put()
  }

  // Under each window's own keys: the places to take it by.
  component Handle: MouseArea {
    id: handle
    property string what: ""
    property real startX: 0
    property real startY: 0
    property bool gone: false
    signal rolled()
    signal doubled()
    anchors.fill: parent
    onPressed: function(mouse) {
      var at = mapToItem(null, mouse.x, mouse.y)
      startX = at.x
      startY = at.y
      gone = false
      root.lift(what)
      keys.forceActiveFocus()
    }
    onPositionChanged: function(mouse) {
      if (!pressed || what === "stage" && root.full) return
      var at = mapToItem(null, mouse.x, mouse.y)
      if (!gone && Math.abs(at.x - startX) + Math.abs(at.y - startY) < 4) return
      gone = true
      root.moving = true
      root.drag(what, at.x - startX, at.y - startY)
    }
    onReleased: drop()
    onCanceled: drop()
    function drop() {
      if (gone) { root.keep(); root.spots[what].docked = undefined }
      root.moving = false
    }
    onDoubleClicked: function(mouse) { if (mouse.y < 14 * root.unit) rolled(); else doubled() }
  }
  // The lower right corner of a window that can be made larger.
  component Grip: MouseArea {
    readonly property string cursorRole: "psize"
    property string what: ""
    property real startX: 0
    property real startY: 0
    property real startW: 0
    property real startH: 0
    x: parent.width - width
    y: parent.height - height
    height: width
    cursorShape: Qt.SizeFDiagCursor
    onPressed: function(mouse) {
      var at = mapToItem(null, mouse.x, mouse.y)
      startX = at.x; startY = at.y
      startW = root.spots[what].w; startH = root.spots[what].h
      root.moving = true
      root.raise(what)
    }
    onPositionChanged: function(mouse) {
      if (!pressed) return
      var at = mapToItem(null, mouse.x, mouse.y)
      root.stretch(what, startW + at.x - startX, startH + at.y - startY)
    }
    onReleased: { root.moving = false; root.keep() }
    onCanceled: root.moving = false
  }

  FocusScope {
    id: keys
    anchors.fill: parent
    opacity: reveal.revealed && root.ready ? 1 : 0
    focus: true
    Keys.onPressed: function(event) {
      event.accepted = menu.key(event) || root.model.key(event) || !root.model.lyricsPrompt && !root.full && Skin.winampShowPl && low.key(event)
    }

    Item {
      id: mainBox
      visible: false
      HoverHandler { id: mainHover }
      Handle { what: "main"; onRolled: Skin.setWinamp({ winampShadeMain: !Skin.winampShadeMain }) }
      WinampLiveDeck {
        model: root.model
        unit: root.unit
        shaded: Skin.winampShadeMain
        onShadeClicked: Skin.setWinamp({ winampShadeMain: !Skin.winampShadeMain })
      }
      WinampDrop { anchors.fill: parent; unit: root.unit; model: root.model; place: "main" }
    }
    Item {
      id: eqBox
      visible: false
      HoverHandler { id: eqHover }
      WinampEqModule {
        model: root.model
        unit: root.unit
        onShadeClicked: Skin.setWinamp({ winampShadeEq: !Skin.winampShadeEq })
        onCloseClicked: Skin.setWinamp({ winampShowEq: false })
        Handle { z: -1; what: "eq"; onRolled: Skin.setWinamp({ winampShadeEq: !Skin.winampShadeEq }) }
      }
      WinampDrop { anchors.fill: parent; unit: root.unit; model: root.model }
    }
    Item {
      id: artBox
      visible: false
      HoverHandler { id: artHover }
      WinampArtModule {
        anchors.fill: parent
        model: root.model
        unit: root.unit
        onShadeClicked: Skin.setWinamp({ winampShadeArt: !Skin.winampShadeArt })
        onCloseClicked: Skin.setWinamp({ winampShowArt: false })
        Handle { z: -1; what: "art"; onRolled: Skin.setWinamp({ winampShadeArt: !Skin.winampShadeArt }) }
      }
      WinampDrop { anchors.fill: parent; unit: root.unit; model: root.model }
    }
    Item {
      id: lowBox
      visible: false
      HoverHandler { id: lowHover }
      WinampBrowserModule {
        id: low
        anchors.fill: parent
        model: root.model
        unit: root.unit
        onShadeClicked: Skin.setWinamp({ winampShadePl: !Skin.winampShadePl })
        onCloseClicked: Skin.setWinamp({ winampShowPl: false })
        Handle { z: -1; what: "pl"; onRolled: Skin.setWinamp({ winampShadePl: !Skin.winampShadePl }) }
      }
      Grip { what: "pl"; visible: !Skin.winampShadePl; width: 18 * root.unit }
      WinampDrop { anchors.fill: parent; unit: root.unit; model: root.model; place: "pl" }
    }
    Item {
      id: stageBox
      visible: false
      HoverHandler { id: stageHover }
      WinampStageModule {
        id: stage
        anchors.fill: parent
        loose: true
        model: root.model
        unit: root.unit
        onShadeClicked: Skin.setWinamp({ winampShadeStage: !Skin.winampShadeStage })
        onCloseClicked: Skin.setWinamp({ winampShowStage: false })
        onFullClicked: root.model.stageFull = !root.model.stageFull
        Handle { z: -1; what: "stage"; onRolled: Skin.setWinamp({ winampShadeStage: !Skin.winampShadeStage }); onDoubled: root.model.stageFull = !root.model.stageFull }
      }
      // Narrow, so the FULL key above it stays whole.
      Grip { what: "stage"; visible: !Skin.winampShadeStage && !root.full; width: 11 * root.unit }
      WinampDrop { anchors.fill: parent; unit: root.unit; model: root.model }
    }
    WinampLyricsPrompt { id: lyrics; z: 100000; anchors.fill: parent; model: root.model; unit: root.unit }
    WinampMenu { id: menu; z: 100001; anchors.fill: parent; unit: root.unit; spec: root.model ? root.model.menu : null; onDone: root.model.menu = null }
    WinampAway { anchors.fill: parent; z: 100002; model: root.model; zone: low.nameZone }
    WinampCursor { id: pointer }
  }
}
