import QtQuick
import QtTest
import Quickshell
import "plugin" as Plugin
import "plugin/skin"
import "plugin/skin/Lrc.js" as Lrc
import "plugin/skin/Visuals.js" as Visuals

// The lyrics and visualizer window of a .wsz skin, the listener behind it, and scrolling.
ShellRoot {
  id: root
  QtObject {
    id: host
    function serviceFor() { return service }
    function hide() { panel.close() }
    property var barConfig: ({layout: {centerEnd: [{id: "itskaitou.omamp"}]}})
  }
  Plugin.Service { id: service; shell: host; manifest: ({id: "itskaitou.omamp"}) }
  Plugin.Panel { id: panel; shell: host; service: service; manifest: ({id: "itskaitou.omamp"}) }

  QtObject {
    id: fake
    property var currentLyricsSong: ({ id: "a", title: "Song", artist: "Someone" })
    property real positionSeconds: 0
    property real lengthSeconds: 200
    property bool lyricsAvailable: true
    property var seeks: []
    function seekSeconds(value) { seeks.push(value) }
  }
  WinampLyrics { id: words; service: fake; active: true }
  QtObject {
    id: line
    property var words: words
    property var service: fake
    property bool stageFull: false
    property bool active: true
    property bool playing: true
    readonly property bool sounding: playing
    property string title: "Song"
    property var menu: null
    function openMenu(from, items) { menu = items() }
  }
  Window {
    id: bench
    width: 560
    height: 340
    visible: true
    WinampStageModule { id: stage; width: 560; height: 340; model: line; unit: 1; onFullClicked: line.stageFull = !line.stageFull }
    ListView { id: list; width: 100; height: 100; visible: false; model: 100; delegate: Item { width: 100; height: 20 } }
    WinampScroll { id: wheel; list: list }
  }
  TestCase { id: hand; name: "hand"; when: false }

  function check(ok, why) { if (!ok) { console.error("WINAMP_STAGE_FAIL", why); Qt.exit(1) } }
  function same(a, b, why) { check(JSON.stringify(a) === JSON.stringify(b), why + ": " + JSON.stringify(a)) }

  function lrc() {
    same(Lrc.parse("[ar:x]\n[00:19.68] 白い壁\r\n[00:29.30]  two  words \n[bad] no\n[01:02] <01:02.10>a <01:03>b"),
      [{ time: 19.68, text: "白い壁" }, { time: 29.3, text: "two words" }, { time: 62, text: "a b" }], "stamps")
    same(Lrc.parse("[00:30.5][00:10.250]again\n[00:20.00]\n[00:21.00]\n[00:40.00]").map(function(l) { return [l.time, l.text] }),
      [[10.25, "again"], [20, ""], [30.5, "again"]], "repeats and pauses")
    same(Lrc.parse("[offset:+500]\n[00:10.00]x")[0].time, 9.5, "offset")
    same([Lrc.parse(""), Lrc.parse(null), Lrc.parse("just words")], [[], [], []], "nothing timed")
    var lines = Lrc.parse("[00:10.00]a\n[00:20.00]b\n[00:30.00]c")
    same([0, 9.99, 10, 19, 25, 999].map(function(t) { return Lrc.lineAt(lines, t) }), [-1, -1, 0, 0, 1, 2], "line at a time")
    same(Lrc.plain("\n\na\n\n\nb\n").map(function(l) { return l.text }), ["a", "", "b"], "plain words")
  }
  function pictures() {
    // The numbers each picture gets stay in range through loud, quiet and long frames.
    var loud = Visuals.still(), state = Visuals.fresh(), news = 0
    loud.bands = loud.bands.map(function() { return 1 })
    for (var i = 0; i < 600; i++) {
      loud.kick = i % 15 ? 0 : 1
      loud.kicks += loud.kick
      news += Visuals.move(state, i % 50 ? 0.016 : 0.1, i % 200 < 100 ? loud : Visuals.still()).length
    }
    check(news > 20 && state.rows.length === Visuals.ROWS && state.rows.every(function(r) { return r.length === 16 && r.every(function(v) { return v > 0 && v < 1.5 }) }), "the valley is filled")
    check(state.bands.concat(state.peaks).every(function(v) { return v >= 0 && v <= 1.0001 }) && state.travel >= 0 && state.travel < 1 && state.fall.every(isFinite), "in range")
    check(state.peaks.every(function(v, i) { return v >= state.bands[i] - 1e-9 }), "a peak is never under its bar")
    check(Visuals.LETTERS.length === 96 && Visuals.pitch("scope", 900) >= 3 && Visuals.pitch("scope", 3840) > Visuals.pitch("scope", 900), "letters")
    var odd = Visuals.palette({ list: "#ffffff", fx: { level: ["#eeeeee", "#eeeeee", "#eeeeee", "#eeeeee"] } })
    check(odd.bars.every(function(c) { return Visuals.contrast(c, odd.ground) >= 2 }), "pale colors can be seen")
  }
  function sweep() {
    var lines = Lrc.parse("[00:10.00]one two\n[00:14.00]three\n[00:18.00]\n[01:20.00]four\n[01:22.00]the end")
    function near(a, b, why) { check(Math.abs(a - b) < 0.002, why + ": " + a) }
    near(Lrc.sung(lines, 0, 10), 0, "starts empty")
    near(Lrc.sung(lines, 0, 9), 0, "never before")
    near(Lrc.sung(lines, 0, 10 + 4 * 0.94 / 2), 0.5, "half")
    near(Lrc.sung(lines, 0, 13.9), 1, "whole just before the next")
    var last = 0
    for (var t = 10; t < 14; t += 0.05) { var now = Lrc.sung(lines, 0, t); check(now >= last, "only forward"); last = now }
    var gap = Lrc.parse("[00:10.00]short\n[01:10.00]next")
    near(Lrc.sung(gap, 0, 16), 1, "not drawn out over a long break")
    check(Lrc.sung(lines, 4, 82.5) > 0.1 && Lrc.sung(lines, 4, 90) === 1, "the last line")
    check(Lrc.sung([{ time: -1, text: "x" }], 0, 3) === 1 && Lrc.sung(lines, -1, 3) === 1, "nothing timed is whole")
    same([Lrc.after(lines, -1), Lrc.after(lines, 1), Lrc.after(lines, 4)], [0, 3, -1], "the next with words")
  }
  function above() {
    var long_ = "\u771f\u591c\u4e2d\u306e\u30e9\u30e0\u30cd\u307e\u3060\u51b7\u305f\u3044\u6539\u672d\u306e\u5411\u3053\u3046\u624b\u3092\u632f\u3063\u3066\u671d\u304c\u6765\u308b\u307e\u3067\u3053\u3053\u306b\u3044\u3066 and all the lights along the road are going out tonight"
    var before = words.lines
    stage.pick("lyrics-vis")
    ;[[560, 340], [1280, 760], [2560, 1440]].forEach(function(size) {
      stage.width = size[0]
      stage.height = size[1]
      ;["la", "One more song before the train", long_].forEach(function(text) {
        words.show({ status: "synced", lines: [{ time: 1, text: text }, { time: 30, text: text }] })
        fake.positionSeconds = 3
        words.anchor(3)
        check(stage.karaoke.visible && stage.karaoke.line === text, "sung now")
        check(stage.karaoke.upper >= 0.72 * stage.karaoke.height, "the picture stays clear at " + size + ": " + stage.karaoke.upper / stage.karaoke.height)
      })
    })
    stage.width = 560
    stage.height = 340
    words.show({ status: "synced", lines: before })
  }
  // Every picture, warmed up, at two sizes, kept for the script to look at.
  readonly property var shown: { var out = []; Skin.winampVisuals.forEach(function(v) { [[560, 340], [1180, 690], [250, 160]].forEach(function(s) { out.push([v, s[0], s[1]]) }) }); return out }
  property int nth: 0
  property int kept: 0
  property bool ready: false
  Timer {
    id: camera
    interval: 320
    repeat: true
    onTriggered: {
      if (root.nth > 0) {
        var one = root.shown[root.nth - 1]
        stage.visual.grabToImage(function(image) { root.check(image.saveToFile(Quickshell.env("WINAMP_STAGE_PICTURES") + "/" + one.join("-") + ".png"), "kept"); root.kept++ })
      }
      if (root.nth === root.shown.length) { stop(); root.ready = true; return }
      var next = root.shown[root.nth++]
      stage.width = next[1]
      stage.height = next[2]
      stage.pick("vis")
      stage.show(next[0])
    }
  }
  function scrolling() {
    list.forceLayout()
    wheel.turn(-1, -120)
    check(Math.abs(list.contentY - 4) < 0.6, "one pixel of the touchpad is four: " + list.contentY)
    wheel.turn(-8, 0)
    check(Math.abs(list.contentY - 36) < 0.6, "eight are 32: " + list.contentY)
    wheel.turn(0, -120)
    check(Math.abs(list.contentY - 36 - Skin.wpx(140)) < 0.6, "a notch: " + list.contentY)
    wheel.turn(-99999, 0)
    check(list.contentY === 1900, "stops at the end: " + list.contentY)
    wheel.turn(99999, 0)
    check(list.contentY === 0 && !wheel.turn(0, 0), "and at the start")
  }
  function sung() {
    check(words.status === "synced" && words.lines.length === 3 && words.current === -1, "words: " + words.status)
    fake.positionSeconds = 12
    check(words.current === 0 && words.line === "one", "first line")
    fake.positionSeconds = 24.97
    check(words.current === 1, "just before its stamp")
    words.seekTo(2)
    check(fake.seeks[0] === 30.5 && words.current === 2, "a line goes to its time")
    var button = null
    ;["lyrics", "lyrics-vis", "vis"].forEach(function(mode) {
      stage.pick(mode)
      check(Skin.winampStageMode === mode && stage.view.visible === (mode === "lyrics") && stage.karaoke.visible === (mode === "lyrics-vis") && stage.visual.visible === (mode !== "lyrics"), "shows " + mode)
    })
    // Any picture can be had without leaving the karaoke; from the words alone it comes in under them.
    stage.pick("lyrics-vis")
    Skin.winampVisuals.forEach(function(name) { stage.show(name); check(Skin.winampStageMode === "lyrics-vis" && stage.visual.mode === name, "behind the words: " + name) })
    stage.turn(1)
    check(Skin.winampStageVis === "milkdrop" && Skin.winampStageMode === "lyrics-vis", "round again")
    stage.pick("lyrics")
    stage.show("rain")
    check(Skin.winampStageMode === "lyrics-vis", "words stay")
    stage.pick("vis")
    stage.turn(-1)
    hand.mouseDoubleClickSequence(stage, 200, 120)
    check(line.stageFull, "double click fills")
    hand.mouseClick(stage, 530, 315)
    check(!line.stageFull, "FULL goes back")
    stage.pick("lyrics")
    Skin.setWinamp({ winampShadeStage: true })
    check(stage.shaded && stage.strip === "three", "the strip tells the line: " + stage.strip)
    Skin.setWinamp({ winampShadeStage: false })
    Skin.loadWinamp({ winampStageMode: "x", winampStageVis: 4, winampPlaces: { unit: 1, main: [1, 2], art: [1, 2], pl: [1, 2, 3, 4], stage: [1, 2] } })
    check(Skin.winampStageMode === "lyrics" && Skin.winampStageVis === "milkdrop" && Skin.winampPlaces === null, "odd values refused")
    ;[["spectrum", "spectrum", "vis", "spectrum"], ["wave", "wave", "vis", "scope"], ["lyrics-vis", "plasma", "lyrics-vis", "milkdrop"], ["lyrics", "tunnel", "lyrics", "horizon"], ["vis", "wire", "vis", "wire"]].forEach(function(kept) {
      Skin.loadWinamp({ winampStageMode: kept[0], winampStageVis: kept[1] })
      check(Skin.winampStageMode === kept[2] && Skin.winampStageVis === kept[3], "kept from before: " + kept)
    })
  }
  // Which keys this song leaves lit, and what shows for each of the three picks.
  function offers(read, sing, state, why) {
    same([stage.can("lyrics"), stage.can("lyrics-vis"), stage.can("vis")], [read, sing, true], state + ": keys")
    stage.choose(stage, true)
    same(line.menu.slice(0, 3).map(function(one) { return !one.off }), [read, sing, true], state + ": menu")
    same(["lyrics", "lyrics-vis", "vis"].map(function(pick) { stage.pick(pick); check(Skin.winampStageMode === pick, "the pick stays"); return stage.mode }),
      [read ? "lyrics" : "vis", sing ? "lyrics-vis" : "vis", "vis"], state + ": shown")
    if (why) check(stage.why("lyrics-vis") === why, state + ": " + stage.why("lyrics-vis"))
    stage.pick("lyrics-vis")
    check(stage.karaoke.visible === (sing && words.status === "synced"), state + ": sung line")
    check(stage.visual.visible, state + ": a picture either way")
  }
  function states() {
    var before = { status: words.status, lines: words.lines }, line_ = [{ time: -1, text: "x" }]
    words.show({ status: "instrumental", lines: [] }); offers(false, false, "instrumental", "Instrumental")
    words.show({ status: "none", lines: [] }); offers(false, false, "none", "No lyrics for this track")
    words.show({ status: "error", lines: [] }); offers(true, false, "error", "The lyrics could not be loaded")
    words.show({ status: "missing", lines: [] }); offers(true, false, "missing", "Synced lyrics need Omasing")
    words.show({ status: "loading", lines: [] }); offers(true, false, "loading", "Looking for the lyrics")
    words.show({ status: "plain", lines: line_ }); offers(true, false, "plain", "No synced timing for this track")
    words.show(before); offers(true, true, "synced", "")
  }
  property int step: 0
  property int frames: 0
  onReadyChanged: { line.playing = false; clock.start() }
  property int heard: 0
  Timer {
    id: clock
    interval: 500
    running: true
    repeat: true
    onTriggered: {
      root.step++
      if (root.step === 1) { root.lrc(); root.scrolling(); service.auth.loggedIn = true; service.auth.sessionChecked = true; service.currentUserId = "me" }
      else if (root.step === 3) { root.pictures(); root.sweep(); root.sung(); root.above(); root.states(); fake.currentLyricsSong = ({ id: "b", title: "Plain", artist: "x" }) }
      else if (root.step === 5) { root.check(words.status === "plain" && words.lines.length === 2, "plain: " + words.status); root.check(Skin.winampStageMode === "lyrics-vis" && stage.mode === "vis" && !stage.karaoke.visible, "no guessed line"); fake.currentLyricsSong = ({ id: "c", title: "None", artist: "x" }) }
      else if (root.step === 7) { root.check(words.status === "none", "none: " + words.status); root.check(Skin.winampStageMode === "lyrics-vis" && stage.mode === "vis", "still wished for"); fake.currentLyricsSong = null; root.check(words.status === "none", "no song"); fake.currentLyricsSong = ({ id: "a", title: "Song", artist: "Someone" }); root.check(words.status === "synced" && stage.mode === "lyrics-vis" && stage.karaoke.visible, "karaoke is back by itself") }
      else if (root.step === 8) {
        // The listener: on for a picture that moves, off when it stops.
        stage.pick("vis")
        root.check(WinampAudio.wanted, "wants to listen")
      } else if (root.step === 11) {
        root.check(WinampAudio.listening && WinampAudio.live && WinampAudio.bands32.length === 32 && WinampAudio.energy > 0.02, "hears: " + WinampAudio.live + " " + WinampAudio.energy)
        line.playing = false
        root.check(!WinampAudio.wanted && !WinampAudio.live, "paused")
        root.frames = stage.visual.frames
      } else if (root.step === 12) {
        root.check(!WinampAudio.listening, "stopped")
        root.check(stage.visual.frames === root.frames, "still while paused")
        line.playing = true
        camera.start()
        clock.stop()
      } else if (root.step === 13) {
        root.check(root.kept === root.shown.length, "pictures: " + root.kept)
        // Nothing is drawn for a rolled-up or a closed window.
        line.playing = true
        Skin.setWinamp({ winampShadeStage: true })
        root.check(!stage.visual.moving && !WinampAudio.wanted, "rolled up")
        Skin.setWinamp({ winampShadeStage: false })
        root.check(stage.visual.moving, "and on again")
        Skin.setCalm(true)
        root.check(!stage.visual.moving && !WinampAudio.wanted, "calm")
        Skin.setCalm(false)
        bench.visible = false
        root.check(!stage.visual.moving && !WinampAudio.wanted, "closed")
        panel.currentTab = "library"
        panel.open("{}")
        Skin.setWinamp({ winampShowStage: true, winampStageMode: "vis" })
      } else if (root.step === 0) { }
      else if (root.step === 14) Skin.setWinamp({ winampMode: "tiled" })
      else if (root.step === 15) Skin.setWinamp({ winampMode: "floating" })
      else if (root.step === 16) { panel.close(); console.log("WINAMP_STAGE_PASS"); Qt.quit() }
    }
  }
}
