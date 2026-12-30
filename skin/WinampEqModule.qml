import QtQuick
import "."

// The equalizer window, 275 by 116, from the skin's own eqmain.bmp; rolled up, the strip of
// eq_ex.bmp. It turns the sound of files and YouTube songs (WinampLocalEngine); what Spotify
// plays stays as it is.
Item {
  id: root
  property var model: null
  property real unit: 1
  property bool shaded: Skin.winampShadeEq
  readonly property color ledInk: {
    var raw = Skin.worn && (Skin.worn.ledOn || Skin.worn.accent) ? Qt.color(Skin.worn.ledOn || Skin.worn.accent) : Qt.color("#00ff00")
    var lum = 0.2126 * raw.r + 0.7152 * raw.g + 0.0722 * raw.b
    if (lum >= 0.35) return raw
    if (Math.max(raw.r, raw.g, raw.b) < 0.08) return Qt.color("#ffffff")
    return Qt.rgba(raw.r + (1 - raw.r) * 0.72, raw.g + (1 - raw.g) * 0.72, raw.b + (1 - raw.b) * 0.72, 1)
  }
  signal shadeClicked()
  signal closeClicked()
  readonly property var names: ["60", "170", "310", "600", "1K", "3K", "6K", "12K", "14K", "16K"]
  // In dB. The well-known ones are Winamp's own; City Pop and Jazz are ours.
  readonly property var presets: [
    ["Flat", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]],
    ["Rock", [8, 4.8, -5.6, -8, -3.2, 4, 8.8, 11.2, 11.2, 11.2]],
    ["Pop", [-1.6, 4.8, 7.2, 8, 5.6, 0, -2.4, -2.4, -1.6, -1.6]],
    ["City Pop", [5, 4, 2, 0, -1, 0, 2, 4, 5, 5]],
    ["Bass Boost", [9.6, 9.6, 9.6, 5.6, 1.6, -4, -8, -10.4, -11.2, -11.2]],
    ["Club", [0, 0, 8, 5.6, 5.6, 5.6, 3.2, 0, 0, 0]],
    ["Dance", [9.6, 7.2, 2.4, 0, 0, -5.6, -7.2, -7.2, 0, 0]],
    ["Full Bass & Treble", [7.2, 5.6, 0, -7.2, -4.8, 1.6, 8, 11.2, 12, 12]],
    ["Headphones", [4.8, 11.2, 5.6, -3.2, -2.4, 1.6, 4.8, 9.6, 12, 12]],
    ["Jazz", [4, 3, 1, 2, -1.5, -1.5, 0, 1.5, 3, 3.5]],
    ["Techno", [8, 5.6, 0, -5.6, -4.8, 0, 8, 9.6, 9.6, 8.8]],
    ["Soft", [4.8, 1.6, 0, -2.4, 0, 4, 8, 9.6, 11.2, 12]]
  ]

  readonly property string cursorRole: "eqnormal"
  Item { readonly property string cursorRole: "eqtitle"; width: root.width; height: 14 * root.unit }
  implicitWidth: Math.round(275 * unit * Skin.dpr) / Skin.dpr
  implicitHeight: Math.round((shaded ? 14 : 116) * unit * Skin.dpr) / Skin.dpr
  width: implicitWidth
  height: implicitHeight

  // What the pointer is on, in the main window's title line.
  function say(words) { if (model) model.hint = words }
  onShadedChanged: say("")
  onVisibleChanged: say("")
  Component.onDestruction: say("")

  function valueOf(band) { return band < 0 ? Skin.winampEqPreamp : Skin.winampEqBands[band] || 0 }
  function wordsFor(band) {
    var db = valueOf(band) * 12
    return (band < 0 ? "PREAMP" : "EQ " + names[band] + " HZ") + ": " + (db > 0.04 ? "+" : "") + (Math.abs(db) < 0.05 ? 0 : db).toFixed(1) + " DB"
  }
  function setBand(band, value) {
    var v = Math.round(Math.max(-1, Math.min(1, value)) * 1000) / 1000
    if (v === valueOf(band)) return
    if (band < 0) { Skin.setWinamp({ winampEqPreamp: v }); return }
    var next = Skin.winampEqBands.slice()
    next[band] = v
    Skin.setWinamp({ winampEqBands: next, winampEqPreset: "Custom" })
  }
  function pickPreset(name) {
    var found = presets.find(function(one) { return one[0] === name })
    if (found) Skin.setWinamp({ winampEqPreset: name, winampEqBands: found[1].map(function(db) { return Math.round(db / 12 * 1000) / 1000 }) })
  }

  // The curve through the ten bands, 113 by 19 picture pixels: a natural spline, a dot wide,
  // each step joined to the one before. Kept as level runs, { x, y, w }.
  readonly property var curve: {
    var bands = Skin.winampEqBands, n = 10, ys = [], m = [], c = [], d = [], i, x
    for (i = 0; i < n; i++) ys.push((1 - (bands[i] || 0)) * 9)
    for (i = 0; i < n; i++) {
      if (i === 0 || i === n - 1) { c.push(0); d.push(0); continue }
      var by = 4 - c[i - 1]
      c.push(1 / by)
      d.push((6 * (ys[i - 1] - 2 * ys[i] + ys[i + 1]) - d[i - 1]) / by)
    }
    m[n - 1] = 0
    for (i = n - 2; i >= 0; i--) m[i] = d[i] - c[i] * m[i + 1]
    var rows = [], out = [], last = -1
    for (i = 0; i < 19; i++) rows.push(null)
    for (x = 0; x <= 108; x++) {
      i = Math.min(n - 2, Math.floor(x / 12))
      var t = x / 12 - i, s = 1 - t
      var y = s * ys[i] + t * ys[i + 1] + ((s * s * s - s) * m[i] + (t * t * t - t) * m[i + 1]) / 6
      y = Math.max(0, Math.min(18, Math.round(y)))
      if (last < 0) last = y
      for (var row = Math.min(y, last); row <= Math.max(y, last); row++) {
        var run = rows[row]
        if (run && run.x + run.w === x + 2) run.w++
        else { run = rows[row] = { x: x + 2, y: row, w: 1 }; out.push(run) }
      }
      last = y
    }
    return out
  }
  function inkAt(row) {
    if (!Skin.winampEqOn) return Skin.worn.dim || "#808080"
    var line = Skin.worn.eqLine
    if (Skin.eqOwn && line && line.length === 19) return line[row]
    // From the spectrum's colors, low to high.
    var level = Skin.worn.fx && Skin.worn.fx.level || ["#00ff00"]
    return level[Math.min(level.length - 1, Math.floor((18 - row) / 19 * level.length))]
  }

  component Art: Image {
    property string art: ""
    source: Skin.eqArt(art)
    smooth: false
    fillMode: Image.Stretch
  }
  component TitleKey: MouseArea {
    property string cursorRole: ""
    property string tip: ""
    property string down: ""
    y: 3 * root.unit
    width: 9 * root.unit
    height: 9 * root.unit
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: tip
    onEntered: root.say(tip)
    onExited: root.say("")
    Art { anchors.fill: parent; visible: parent.pressed && art !== ""; art: parent.down }
  }
  component EqKey: MouseArea {
    id: key
    property string art: ""
    property string tip: ""
    property bool lit: false
    y: 18 * root.unit
    height: 12 * root.unit
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: tip
    onEntered: root.say(tip)
    onExited: root.say("")
    onTipChanged: if (containsMouse) root.say(tip)
    Art { anchors.fill: parent; art: key.art + (key.lit ? "-on" : "") + (key.pressed ? "-down" : "") }
    Rectangle {
      visible: key.lit
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 2 * root.unit; rightMargin: 2 * root.unit }
      height: Math.max(2, Math.round(2 * root.unit))
      color: "#000000"
      opacity: 0.7
      Rectangle { anchors.fill: parent; anchors.margins: 0.5; color: root.ledInk }
    }
    Rectangle {
      visible: key.containsMouse
      anchors.fill: parent
      color: "transparent"
      border.width: 1
      border.color: Skin.worn.accent || "#ffffff"
      opacity: 0.85
    }
  }
  component Slider: Item {
    id: slider
    readonly property string cursorRole: "eqslid"
    property int band: -1
    readonly property real value: root.valueOf(band)
    // Frame 0 is the lowest setting, 27 the highest.
    readonly property int frame: Math.max(0, Math.min(27, Math.round((value + 1) / 2 * 27)))
    y: 38 * root.unit
    width: 14 * root.unit
    height: 63 * root.unit
    Accessible.role: Accessible.Slider
    Accessible.name: root.wordsFor(band)
    onValueChanged: if (area.containsMouse || area.pressed) root.say(root.wordsFor(band))
    Item {
      anchors.fill: parent
      clip: true
      Art {
        art: "eq-sliders"
        x: -(slider.frame % 14) * 15 * root.unit
        y: -Math.floor(slider.frame / 14) * 65 * root.unit
        width: 209 * root.unit
        height: 129 * root.unit
      }
    }
    Art {
      id: thumb
      art: area.pressed ? "eq-thumb-down" : "eq-thumb"
      x: root.unit
      y: Math.floor((1 - slider.value) / 2 * 51) * root.unit
      width: 11 * root.unit
      height: 11 * root.unit
    }
    MouseArea {
      id: area
      property real grab: 0
      property bool done: false
      anchors.fill: parent
      hoverEnabled: true
      preventStealing: true
      cursorShape: Qt.PointingHandCursor
      function follow(y) {
        var v = 1 - (y - grab) / (51 * root.unit) * 2
        // The middle is easy to find again.
        root.setBand(slider.band, Math.abs(v) < 0.045 ? 0 : v)
      }
      onEntered: root.say(root.wordsFor(slider.band))
      onExited: if (!pressed) root.say("")
      onPressed: function(mouse) {
        done = false
        // Taken by its handle it does not jump; elsewhere the handle comes to the pointer.
        if (mouse.y >= thumb.y && mouse.y <= thumb.y + thumb.height) grab = mouse.y - thumb.y
        else { grab = 5.5 * root.unit; follow(mouse.y) }
      }
      onPositionChanged: function(mouse) { if (pressed && !done) follow(mouse.y) }
      onDoubleClicked: { done = true; root.setBand(slider.band, 0) }
      onReleased: if (!containsMouse) root.say("")
      onCanceled: root.say("")
    }
    WheelHandler {
      target: null
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      blocking: true
      onWheel: function(event) {
        var by = event.pixelDelta.y ? event.pixelDelta.y / (51 * root.unit) : event.angleDelta.y / 120 / 12
        if (by) root.setBand(slider.band, slider.value + by)
      }
    }
  }

  Loader {
    anchors.fill: parent
    active: !root.shaded
    sourceComponent: Item {
      Art { anchors.fill: parent; art: "eq-bg" }
      Art { width: 275 * root.unit; height: 14 * root.unit; art: "eq-title" }
      EqKey {
        x: 14 * root.unit
        width: 26 * root.unit
        art: "eq-on"
        lit: Skin.winampEqOn
        tip: "EQUALIZER CURVE: " + (lit ? "ON" : "OFF")
        onClicked: Skin.setWinamp({ winampEqOn: !Skin.winampEqOn })
      }
      EqKey {
        x: 40 * root.unit
        width: 32 * root.unit
        art: "eq-auto"
        lit: Skin.winampEqAuto
        tip: "AUTO: " + (lit ? "ON" : "OFF")
        onClicked: Skin.setWinamp({ winampEqAuto: !Skin.winampEqAuto })
      }
      EqKey {
        id: list
        x: 217 * root.unit
        width: 44 * root.unit
        art: "eq-presets"
        tip: "PRESET: " + Skin.winampEqPreset.toUpperCase()
        onClicked: if (root.model) root.model.openMenu(list, function() {
          return root.presets.map(function(one) {
            return { text: one[0], on: Skin.winampEqPreset === one[0], act: function() { root.pickPreset(one[0]) } }
          })
        }, true)
      }
      Item {
        x: 86 * root.unit
        y: 17 * root.unit
        width: 113 * root.unit
        height: 19 * root.unit
        Art { anchors.fill: parent; art: "eq-graph-bg" }
        Art { y: Math.round((1 - Skin.winampEqPreamp) * 9) * root.unit; width: parent.width; height: root.unit; art: "eq-preamp-line" }
        Repeater {
          // In steps, so a drag moves the pieces it has instead of making new ones.
          model: Math.ceil(root.curve.length / 32) * 32
          Rectangle {
            required property int index
            readonly property var run: root.curve[index] || null
            visible: run !== null
            x: run ? run.x * root.unit : 0
            y: run ? run.y * root.unit : 0
            width: run ? run.w * root.unit : 0
            height: root.unit
            color: run ? root.inkAt(run.y) : "transparent"
          }
        }
      }
      Slider { x: 21 * root.unit }
      Repeater {
        model: 10
        Slider { required property int index; band: index; x: (78 + 18 * index) * root.unit }
      }
    }
  }
  Loader {
    anchors.fill: parent
    active: root.shaded
    sourceComponent: Art { art: "eq-shade" }
  }
  TitleKey { x: 254 * root.unit; tip: root.shaded ? "OPEN UP" : "WINDOWSHADE"; onClicked: root.shadeClicked() }
  TitleKey { x: 264 * root.unit; tip: "CLOSE"; cursorRole: "eqclose"; down: root.shaded ? "" : "eq-close-down"; onClicked: root.closeClicked() }
}
