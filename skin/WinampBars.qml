import QtQuick
import "."

// The spectrum in the skin's own colors (viscolor.txt). It shows what this computer plays; when
// the song comes from a speaker elsewhere nothing can be measured, and the bars only dance.
Item {
  id: root
  property real unit: 1
  property bool playing: false
  property bool strip: false
  property int count: 19
  property var bars: []
  property var peaks: []
  property int tick: 0
  readonly property int step: strip ? 2 : 4
  readonly property int most: strip ? 5 : 16
  readonly property bool moving: playing && visible && Skin.motion && !!Window.window && Window.window.visible
  readonly property string need: strip ? "strip" : "bars"
  onMovingChanged: WinampAudio.watch(root, moving, need)
  Component.onDestruction: WinampAudio.watch(root, false)
  width: count * step * unit
  height: most * unit
  signal ticked()

  function rest() {
    var low = [], top = []
    for (var i = 0; i < count; i++) { low.push(4 + i * 7 % 11); top.push(low[i]) }
    bars = low
    peaks = top
  }
  Component.onCompleted: { rest(); WinampAudio.watch(root, moving, need) }
  // How high bar `i` stands in what is heard, 0 to 15.
  function heard(i) {
    if (count === 19) return WinampAudio.bands19[i] * 15
    var at = count > 1 ? i * 31 / (count - 1) : 0, low = Math.floor(at), all = WinampAudio.bands32
    return (all[low] + (all[Math.min(31, low + 1)] - all[low]) * (at - low)) * 15
  }
  Connections {
    target: WinampAudio
    enabled: root.moving && WinampAudio.live
    function onFrameChanged() {
      var next = [], top = []
      for (var i = 0; i < root.count; i++) {
        next.push(root.heard(i))
        top.push(Math.max(next[i], (root.peaks[i] || 0) - (WinampAudio.need === "strip" ? .48 : .16)))
      }
      root.bars = next
      root.peaks = top
      root.ticked()
    }
  }
  Timer {
    interval: root.strip ? 125 : 83
    repeat: true
    running: root.moving && !WinampAudio.live
    onTriggered: {
      var next = [], top = [], t = ++root.tick
      for (var i = 0; i < root.count; i++) {
        var goal = Math.max(1, Math.min(15, 8 + 5 * Math.sin(t * .31 + i * .9) + 4 * Math.sin(t * .77 + i * 2.1) - i % 19 * .18))
        next.push(root.bars[i] + (goal - root.bars[i]) * .6)
        top.push(Math.max(next[i], root.peaks[i] - .35))
      }
      root.bars = next
      root.peaks = top
      root.ticked()
    }
  }
  Repeater {
    model: root.count
    Item {
      required property int index
      readonly property int high: Math.round((root.bars[index] || 0) * (root.strip ? 1 / 3 : 1))
      x: index * root.step * root.unit
      width: (root.strip ? 1 : 3) * root.unit
      height: root.most * root.unit
      Item {
        clip: true
        width: parent.width
        height: Math.round(parent.high * root.unit * Skin.dpr) / Skin.dpr
        y: parent.height - height
        WinampArt { art: "w-bar"; unit: root.unit; height: root.most * root.unit; y: parent.height - height }
      }
      Rectangle {
        visible: !root.strip
        width: parent.width
        height: root.unit
        y: parent.height - (1 + Math.min(15, Math.round(root.peaks[index] || 0))) * root.unit
        color: Skin.worn.fx && Skin.worn.fx.peak || Skin.worn.ink
      }
    }
  }
}
