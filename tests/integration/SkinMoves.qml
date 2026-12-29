import QtQuick
import Quickshell
import "plugin/skin"

// Which moves a skin gets. MOVE_SET names the set a skin asks for by
// `moveset.profile`; without it a skin keeps the default moves. Every move runs
// to its end on a clock driven from here, with a skin that names no move colors.
ShellRoot {
  id: root
  readonly property string wanted: Quickshell.env("MOVE_SET") || "default"
  // These sets have a few moves each; their skins leave the other moments out by `moveset.events`.
  readonly property var few: ({ winamp: 3 })
  readonly property bool partial: few[wanted] !== undefined
  readonly property bool oneLook: wanted === "winamp"
  property var calls: []
  Item {
    width: 900
    height: 600
    Item { id: list; x: 150; y: 60; width: 700; height: 400 }
    Item { id: row; x: 150; y: 110; width: 700; height: 50 }
    Item { id: key; x: 420; y: 520; width: 36; height: 32 }
    Item { id: slider; property real shownProgress: 0.8; property bool dragging: false; x: 740; y: 530; width: 110; height: 16 }
    Item { id: player; x: 10; y: 480; width: 880; height: 110 }
    MoveLayer {
      id: moves
      anchors.fill: parent
      place: function(name) {
        return { list: list, playing: row, volume: slider, refresh: key, sort: key, sleep: key, player: player }[name] || null
      }
    }
  }
  function check(ok, why) { if (!ok) { console.error("SKIN_MOVES_FAIL", why); Qt.exit(1) } }
  function leftOut() {
    var touched = 0, touch = function() { touched++ }
    moves.decoy(); moves.snooze(90)
    check(!moves.beam(700, { x: 75, y: 55, w: 350, h: 25, set: touch }, touch, 3), "remove ran")
    check(!moves.comeBack(function() { touch(); return [] }, touch), "undo ran")
    check(!moves.lift([{ from: 0, to: 3, set: touch, rect: touch }], 52), "sort ran")
    check(!moves.engine.busy && !touched, "a moment the skin leaves out did something")
    check(moves.skips("decoy") && moves.skips("snooze") && !moves.skips("pulse") && moves.skips("slash") === oneLook, "wrong moments left out")
  }
  function finish(name, key) {
    check(moves.engine.on(key), name + " did not start")
    for (var i = 0; i < 700 && moves.engine.busy; i++) moves.engine.step(10)
    check(!moves.engine.busy, name + " never ended")
    moves.engine.L.begin()
  }
  Timer {
    interval: 600
    running: true
    onTriggered: {
      root.check(Skin.on && moves.ready, "the skin is not on")
      root.check(moves.profile === root.wanted, "profile is " + moves.profile)
      root.check(Object.keys(moves.own).length === (root.wanted === "default" ? 0 : root.partial ? root.few[root.wanted] : 10), "wrong set of moves")
      root.check(moves.engine.host.mode() === Skin.mode, "the moves do not know the mode")
      for (var name in moves.own) root.check(typeof moves.engine[name] === "function", name + " stands in for no default move")
      if (root.wanted !== "default") {
        for (var round = 0; round < 2; round++) {
          moves.pulse(key, round === 0); root.finish("pulse", "pulse")
          moves.charm(key, round ? null : row, 60, true); root.finish("like", "charm")
          moves.charm(key, row, 60, false); root.finish("unlike", "charm")
          moves.tide(0.1); root.finish("volume", "tide")
          if (!root.partial) {
          moves.decoy(); root.finish("loading", "decoy")
          moves.snooze(90); root.finish("sleep", "snooze")
          var shut = -1, last = 0
          moves.beam(700, { x: 75, y: 55, w: 350, h: 25, set: function(dx, dy, f) { last = f } }, function(k) { shut = k }, 3)
          root.finish("remove", "beam")
          root.check(shut === 1 && last === -1, "remove left the row behind")
          moves.comeBack(function() { return [moves.cells(row)] }, function(k) { shut = k }); root.finish("undo", "back")
          root.check(shut === 1, "undo left a gap")
          var at = null
          moves.lift([{ from: 0, to: 3, set: function(x, y, up) { at = [x, y, up] }, rect: function() { return moves.cells(row) } }], 52)
          root.finish("sort", "lift")
          root.check(at[0] === 0 && at[1] === 0 && !at[2], "sort left a row out of place")
          } else root.leftOut()
          if (root.oneLook) continue
          var rows = null, done = 0
          moves.start(function() { moves.play(round ? "slash" : "daybreak", round
            ? [function(r) { rows = r }, function(d) { }, function() { done++ }]
            : [400, function(r) { rows = r }, function() { done++ }]) })
          root.finish("look change", "theme")
          root.check(done === 1 && rows && rows.every(function(r) { return r.length === 1 }), "the old look was not cleared")
          root.check(moves.emblemLight === 0, "the emblem stayed on screen")
        }
        Skin.setCalm(true)
        root.check(!moves.start(function() { }), "a move ran while Calm was on")
      }
      console.log("SKIN_MOVES_PASS")
      Qt.quit()
    }
  }
}
