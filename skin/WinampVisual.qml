import QtQuick
import qs.Commons as Commons
import "."
import "Visuals.js" as Visuals

// The visualizers: "milkdrop", "horizon", "spectrum", "wire", "scope" or "rain". The graphics card
// draws each picture small, one texel to a dot, over the glow of the frame before, and then writes it
// large as letters, blocks and braille in the skin's own colors. Nothing runs while nothing moves.
Item {
  id: root
  property string mode: "milkdrop"
  property bool playing: false
  readonly property var kinds: ({ milkdrop: 0, horizon: 1, spectrum: 2, wire: 3, scope: 4, rain: 5 })
  readonly property var entry: {
    var list = Skin.winampVisualizerCatalog || []
    for (var i = 0; i < list.length; i++) if (list[i].id === mode) return list[i]
    return list.length ? list[0] : ({ id: "milkdrop", name: "MILKDROP", style: 0, builtin: true })
  }
  readonly property bool customEntry: !!entry && !entry.builtin && !!entry.url
  readonly property var colors: Visuals.palette(Skin.worn)
  readonly property color ground: colors.ground
  readonly property bool shown: visible && !!Window.window && Window.window.visible
  readonly property bool moving: playing && shown && Skin.motion
  readonly property int pitch: Visuals.pitch(mode, width * Skin.dpr)
  readonly property int cols: Math.max(4, Math.ceil(width * Skin.dpr / pitch / 2))
  readonly property int rows: Math.max(2, Math.ceil(height * Skin.dpr / pitch / 4))
  readonly property bool drawn: width >= 8 && height >= 8
  property var memory: Visuals.fresh()
  // Frames left to draw for a picture that then stands still.
  property int owed: 0
  property int frames: 0
  clip: true

  onMovingChanged: { WinampAudio.watch(root, moving); if (!moving) owed = 0 }
  Component.onCompleted: { WinampAudio.watch(root, moving); paint(); valley(); settle() }
  // The two buffers feed each other, and Qt keeps items that hold each other in a window even after it
  // is gone. So they let go as soon as this one leaves its window.
  readonly property bool homed: !!Window.window
  Component.onDestruction: { WinampAudio.watch(root, false); picture.prev = null; glass.picture = null; glass.letters = null }
  onShownChanged: settle()
  // Only the picture on show is kept up to date.
  onModeChanged: { valley(); settle() }
  onColsChanged: settle()
  onRowsChanged: settle()
  onColorsChanged: { paint(); settle() }
  function settle() { if (!moving) owed = 45 }

  function square(list, from) { var v = list.slice(from, from + 16); while (v.length < 16) v.push(0); return Qt.matrix4x4(v) }
  function valley() { for (var i = 0; i < Visuals.ROWS; i++) row(i) }
  function row(i) { picture["h" + i] = square(memory.rows[i], 0) }
  function paint() {
    var list = colors.bars.concat(colors.scope, [colors.peak, colors.ground, colors.ground])
    for (var m = 0; m < 6; m++) {
      var v = []
      for (var c = 0; c < 4; c++) for (var k = 0; k < 4; k++) v.push(c === 3 ? 0 : Visuals.rgb(list[m * 4 + k])[c])
      picture["c" + m] = Qt.matrix4x4(v)
    }
  }
  function advance(step) {
    var heard = WinampAudio, sound = { bands: heard.bands32, wave: heard.wave, energy: heard.energy, bass: heard.bass, mid: heard.mid, treble: heard.treble, kick: heard.kick, snare: heard.snare, kicks: heard.kicks }
    if (!moving) sound = Visuals.still()
    var s = memory, news = Visuals.move(s, step, sound)
    if (mode === "horizon" || customEntry) news.forEach(row)
    picture.b0 = square(s.bands, 0); picture.b1 = square(s.bands, 16)
    if (mode === "spectrum" || customEntry) { picture.p0 = square(s.peaks, 0); picture.p1 = square(s.peaks, 16) }
    if (mode === "rain" || customEntry) { picture.f0 = square(s.fall, 0); picture.f1 = square(s.fall, 16) }
    if (mode === "milkdrop" || mode === "scope" || customEntry) { picture.w0 = square(s.wave, 0); picture.w1 = square(s.wave, 16); picture.w2 = square(s.wave, 32) }
    picture.energy = s.energy; picture.bass = s.bass; picture.mid = s.mid; picture.treble = s.treble
    picture.kick = sound.kick; picture.snare = sound.snare
    picture.ring = s.ring; picture.ring2 = s.ring2; picture.spin = s.spin; picture.travel = s.travel; picture.head = s.head
    picture.dt = step
    picture.time = s.time
    glass.time = s.time
    glass.kick = sound.kick
    frames++
  }
  FrameAnimation {
    running: root.drawn && (root.moving || root.owed > 0 && root.shown)
    onTriggered: {
      root.advance(root.moving ? Math.max(0.001, Math.min(0.1, frameTime)) : 0.034)
      if (!root.moving) { kept.scheduleUpdate(); feed.scheduleUpdate(); root.owed-- }
    }
  }

  Rectangle { anchors.fill: parent; color: root.ground }

  ShaderEffect {
    id: picture
    visible: false
    width: root.cols * 2
    height: root.rows * 4
    blending: false
    property var prev: root.homed ? kept : null
    property real time: 0
    property real dt: 0.016
    property real kick: 0
    property real snare: 0
    property real energy: 0
    property real bass: 0
    property real mid: 0
    property real treble: 0
    property real ring: 9
    property real ring2: 9
    property real spin: 0
    property real travel: 0
    property real head: 0
    property size dots: Qt.size(width, height)
    property matrix4x4 b0; property matrix4x4 b1; property matrix4x4 p0; property matrix4x4 p1
    property matrix4x4 w0; property matrix4x4 w1; property matrix4x4 w2; property matrix4x4 f0; property matrix4x4 f1
    property matrix4x4 c0; property matrix4x4 c1; property matrix4x4 c2; property matrix4x4 c3; property matrix4x4 c4; property matrix4x4 c5
    property matrix4x4 h0; property matrix4x4 h1; property matrix4x4 h2; property matrix4x4 h3; property matrix4x4 h4
    property matrix4x4 h5; property matrix4x4 h6; property matrix4x4 h7; property matrix4x4 h8; property matrix4x4 h9
    property matrix4x4 h10; property matrix4x4 h11; property matrix4x4 h12; property matrix4x4 h13; property matrix4x4 h14
    property matrix4x4 h15; property matrix4x4 h16; property matrix4x4 h17; property matrix4x4 h18; property matrix4x4 h19
    fragmentShader: root.customEntry ? root.entry.url : Qt.resolvedUrl("shaders/" + (root.kinds[root.mode] !== undefined ? root.mode : "milkdrop") + ".frag.qsb")
  }
  ShaderEffectSource {
    id: feed
    visible: false
    sourceItem: picture
    live: root.moving
    format: ShaderEffectSource.RGBA16F
    textureSize: Qt.size(root.cols * 2, root.rows * 4)
    smooth: true
    mipmap: true
  }

  // The frame before: a copy taken just before the next one is drawn. (`recursive` would do it in one,
  // but takes the graphics driver down once a second source is about.)
  ShaderEffect { id: copy; visible: false; width: picture.width; height: picture.height; blending: false; property var source: feed }
  ShaderEffectSource { id: kept; visible: false; sourceItem: copy; live: root.moving; format: ShaderEffectSource.RGBA16F; textureSize: feed.textureSize; smooth: true }

  // The letters, each drawn once by the font and read by the shader from then on.
  Grid {
    id: type
    readonly property real wide: root.pitch * 2 / Skin.dpr
    readonly property real high: root.pitch * 4 / Skin.dpr
    visible: false
    columns: 16
    width: wide * 16
    height: high * 6
    Repeater {
      model: 96
      Item {
        required property int index
        width: type.wide
        height: type.high
        Text {
          anchors.centerIn: parent
          text: Visuals.LETTERS.charAt(parent.index)
          color: "#ffffff"
          font.family: Commons.Style.font.family
          font.pixelSize: Math.max(4, Math.round(type.wide / 0.58))
          font.bold: true
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
        }
      }
    }
    onWideChanged: sheet.scheduleUpdate()
  }
  ShaderEffectSource {
    id: sheet
    visible: false
    sourceItem: type
    live: false
    smooth: false
    textureSize: Qt.size(root.pitch * 32, root.pitch * 24)
    onTextureSizeChanged: scheduleUpdate()
  }

  ShaderEffect {
    id: glass
    visible: root.drawn
    width: root.cols * 2 * root.pitch / Skin.dpr
    height: root.rows * 4 * root.pitch / Skin.dpr
    x: Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    y: Math.round((root.height - height) / 2 * Skin.dpr) / Skin.dpr
    blending: false
    property var picture: root.homed ? feed : null
    property var letters: root.homed ? sheet : null
    property real kind: root.entry ? root.entry.style : 0
    property real time: 0
    property real pitch: root.pitch
    property real kick: 0
    property real dark: Visuals.light(root.colors.ground) < 0.2 ? 1 : 0
    property size dots: Qt.size(root.cols * 2, root.rows * 4)
    property size size: Qt.size(root.cols * 2 * root.pitch, root.rows * 4 * root.pitch)
    property color ground: root.ground
    fragmentShader: Qt.resolvedUrl("shaders/letters.frag.qsb")
  }
}
