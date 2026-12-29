import QtQuick
import QtTest
import Quickshell
import "plugin" as Plugin
import "plugin/skin"

// The equalizer window of a .wsz skin, and shuffle and repeat while the local player can
// neither tell nor change them.
ShellRoot {
  id: root
  QtObject {
    id: host
    function serviceFor() { return service }
    function hide() { panel.close() }
    property var barConfig: ({layout: {centerEnd: [{id: "quickshell.spotify"}]}})
  }
  Plugin.Service { id: service; shell: host; manifest: ({id: "quickshell.spotify"}) }
  Plugin.Panel { id: panel; shell: host; service: service; manifest: ({id: "quickshell.spotify"}) }

  // A player as spotifyd shows itself.
  QtObject {
    id: fake
    signal operationFailed(string reason)
    property bool useRemotePlayback: false
    property bool hasLocalPlayer: true
    property var activePlayer: ({ loopSupported: false, shuffleSupported: false })
    property var remotePlayback: ({ repeatMode: "off", shuffle: false })
    property string repeatMode: "off"
    property bool shuffle: false
    property bool sonosControlAvailable: false
    property var asked: []
    function controlQuery(extra) { return extra }
    function remotePlayerAction(method, path, query) { asked.push(method + " " + path + " " + query.state) }
    function cycleRepeat() { asked.push("local repeat") }
    function setShuffle(value) { asked.push("local shuffle " + value) }
    function sonosPlayMode(repeat, shuffle) { return repeat + "/" + shuffle }
    function sendSonosControl(action, value) { asked.push("speaker " + value); return true }
    function told(repeat, on) { remotePlayback = { repeatMode: repeat, shuffle: on } }
  }
  WinampToggles { id: keys; service: fake }
  QtObject { id: line; property string hint: ""; property var menu: null; function openMenu(from, items) { menu = items() } }
  Window {
    id: bench
    width: 275
    height: 116
    visible: true
    WinampEqModule { id: eq; model: line; unit: 1 }
  }
  TestCase { id: hand; name: "hand"; when: false }

  function check(ok, why) { if (!ok) { console.error("WINAMP_EQ_FAIL", why); Qt.exit(1) } }
  function last() { return fake.asked[fake.asked.length - 1] }
  function toggles() {
    ;["context", "track", "off"].forEach(function(want) {
      keys.cycleRepeat()
      check(keys.shownRepeatMode === want, "shown at once: " + want)
      check(last() === "PUT /me/player/repeat " + want, last())
      fake.told(want, false)
      check(keys.pendingRepeat === "" && keys.actualRepeatMode === want, "settled: " + want)
    })
    keys.cycleRepeat()
    fake.operationFailed("no")
    check(keys.shownRepeatMode === "off", "taken back after a failure")
    keys.toggleShuffle()
    check(keys.shownShuffle && last() === "PUT /me/player/shuffle true", "shuffle: " + last())
    fake.told("off", true)
    check(keys.pendingShuffle === -1 && keys.actualShuffle, "shuffle settled")
    fake.activePlayer = { loopSupported: true, shuffleSupported: true }
    keys.cycleRepeat()
    check(last() === "local repeat", "a local player that can repeat does it itself")
    fake.operationFailed("")
    fake.useRemotePlayback = true
    fake.sonosControlAvailable = true
    keys.cycleRepeat()
    check(last() === "speaker context/true", "a Sonos speaker gets its own command: " + last())
  }
  function equalizer() {
    check(eq.height === 116 && Skin.eqOwn, "whole")
    check(eq.presets.length === 12 && eq.presets.every(function(one) { return one[1].length === 10 }), "presets")
    eq.pickPreset("Rock")
    check(Skin.winampEqPreset === "Rock" && Math.abs(Skin.winampEqBands[3] + 0.667) < 0.001, "preset")
    check(eq.curve.length > 10 && eq.curve.every(function(run) { return run.y >= 0 && run.y <= 18 && run.x >= 2 && run.x + run.w <= 111 }), "curve stays inside")
    eq.pickPreset("Flat")
    check(eq.curve.length === 1 && eq.curve[0].y === 9 && eq.curve[0].w === 109, "flat curve")
    // The first band: by its handle, past the top, then twice for the middle.
    hand.mousePress(eq, 85, 68)
    hand.mouseMove(eq, 85, 58)
    check(Skin.winampEqBands[0] > 0.3 && Skin.winampEqBands[0] < 0.5 && Skin.winampEqPreset === "Custom", "drag: " + Skin.winampEqBands[0])
    check(/^EQ 60 HZ: \+\d\.\d DB$/.test(line.hint), "readout: " + line.hint)
    hand.mouseMove(eq, 85, -200)
    hand.mouseRelease(eq, 85, -200)
    check(Skin.winampEqBands[0] === 1, "top")
    hand.mouseDoubleClickSequence(eq, 85, 44)
    check(Skin.winampEqBands[0] === 0, "middle again: " + Skin.winampEqBands[0])
    hand.mouseClick(eq, 28, 45)
    check(Skin.winampEqPreamp > 0.8, "preamp: " + Skin.winampEqPreamp)
    hand.mouseClick(eq, 239, 24)
    check(line.menu && line.menu.length === 12, "preset menu")
    line.menu[3].act()
    check(Skin.winampEqPreset === "City Pop", "from the menu")
    hand.mouseClick(eq, 26, 24)
    check(!Skin.winampEqOn, "off")
    hand.mouseClick(eq, 26, 24)
    Skin.setWinamp({ winampShadeEq: true })
    check(eq.height === 14, "rolled up")
    Skin.setWinamp({ winampShadeEq: false })
    // Odd values in the file.
    Skin.loadWinamp({ winampEqBands: [1, 2], winampEqPreamp: "x", winampEqPreset: "Rock" })
    check(Skin.winampEqBands.length === 10 && Skin.winampEqPreamp === 0 && Skin.winampEqPreset === "Flat", "odd values refused")
    Skin.loadWinamp({ winampEqBands: [9, -9, 0, 0, 0, 0, 0, 0, 0, null] })
    check(Skin.winampEqBands[0] === 1 && Skin.winampEqBands[1] === -1 && Skin.winampEqBands[9] === 0, "held in range")
  }
  property int step: 0
  Timer {
    interval: 500
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 1) { service.auth.loggedIn = true; service.auth.sessionChecked = true; service.currentUserId = "me"; root.toggles() }
      else if (root.step === 3) root.equalizer()
      else if (root.step === 4) {
        Skin.loadWinamp({ winampPlaces: { unit: 1, main: [100, 40], art: [100, 156], pl: [100, 272, 275, 300] } })
        panel.currentTab = "library"
        panel.open("{}")
      } else if (root.step === 5) Skin.setWinamp({ winampShowEq: true })
      else if (root.step === 6) { root.check(panel.winampFloating, "loose"); eq.setBand(2, 0.5) }
      else if (root.step === 8) { panel.close(); console.log("WINAMP_EQ_PASS"); Qt.quit() }
    }
  }
}
