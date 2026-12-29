import QtQuick
import QtTest
import Quickshell
import "plugin/skin"

// The skin's own pointers: the right one for each part, standing aside when they are off or the
// skin has none, and in nobody's way.
ShellRoot {
  id: root
  Window {
    id: bench
    width: 400
    height: 300
    visible: true
    Item {
      id: all
      anchors.fill: parent
      WinampDeck { id: deck; unit: 1; hasTrack: true; onVolumeMoved: function(value) { volume = value } }
      WinampFrame { id: frame; y: 116; width: 275; height: 120; unit: 1 }
      MouseArea { id: under; x: 40; y: 160; width: 100; height: 40; hoverEnabled: true; property int wheels: 0; property int clicks: 0; onClicked: clicks++; onWheel: wheels++ }
      WinampCursor { id: pointer }
    }
  }
  TestCase { id: hand; name: "hand"; when: false }
  function check(ok, why) { if (!ok) { console.error("WINAMP_CURSOR_FAIL", why); Qt.exit(1) } }
  function at(x, y, role, art) {
    hand.mouseMove(all, x, y)
    var file = pointer.spec ? pointer.spec.art.split("/").pop() : ""
    check(pointer.role === role && file === (art ? "c-" + art + ".png" : ""), x + "," + y + ": " + pointer.role + " " + file)
    check(pointer.active === !!art, "shown at " + x + "," + y)
  }
  function parts() {
    check(Skin.customCursorOn && Object.keys(Skin.cursors).length === 7, "seven good ones: " + Object.keys(Skin.cursors))
    at(200, 34, "normal", "normal")
    at(120, 7, "titlebar", "titlebar")
    at(180, 30, "songname", "songname")
    at(100, 77, "posbar", "posbar")
    at(130, 63, "volbal", "volbal")
    check(/^VOLUME/.test(deck.hoverLabel), "the part below still knows of the pointer: " + deck.hoverLabel)
    // Damaged ones and those left out: the next best.
    at(268, 7, "close", "normal")
    at(248, 7, "min", "normal")
    at(100, 124, "ptbar", "titlebar")
    at(100, 200, "pnormal", "normal")
    at(350, 280, "", "")
    check(Skin.cursorSpec("psize")[4].length === 2 && Skin.cursorSpec("psize")[4][1][1] === 200, "a moving one")
    // In nobody's way.
    at(60, 180, "pnormal", "normal")
    check(under.containsMouse, "hover")
    hand.mouseClick(all, 60, 180)
    hand.mouseWheel(all, 60, 180, 0, 120)
    check(under.clicks === 1 && under.wheels === 1, "click and wheel: " + under.clicks + " " + under.wheels)
    // Held, it keeps its shape and goes along.
    hand.mouseMove(all, 120, 63)
    hand.mousePress(all, 120, 63)
    hand.mouseMove(all, 160, 90)
    hand.mouseMove(all, 300, 250)
    check(pointer.held && pointer.role === "volbal" && pointer.active && pointer.px === 300 && pointer.py === 250, "drag: " + [pointer.held, pointer.role, pointer.px, pointer.py])
    check(deck.volume === 1, "the drag arrives: " + deck.volume)
    hand.mouseRelease(all, 300, 250)
    at(130, 63, "volbal", "volbal")
    Skin.setWinamp({ winampCustomCursors: false })
    check(!Skin.customCursorOn && !pointer.active, "off")
    at(120, 7, "", "")
    Skin.loadWinamp({})
    check(Skin.winampCustomCursors, "on unless told otherwise")
    at(120, 8, "titlebar", "titlebar")
  }
  property int step: 0
  Timer {
    interval: 400
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 2) root.parts()
      else if (root.step === 3) Skin.selectSkin("wsz-slip")
      else if (root.step === 5) {
        root.check(Skin.wszDeck && !Skin.customCursorOn && !pointer.active, "a skin without pointers")
        root.at(100, 77, "", "")
        Skin.setWinamp({ winampCustomCursors: false })
      } else if (root.step === 7) { console.log("WINAMP_CURSOR_PASS"); Qt.quit() }
    }
  }
}
