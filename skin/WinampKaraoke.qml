import QtQuick
import "."
import "Lrc.js" as Lrc
import "Visuals.js" as Visuals

// The line being sung, along the bottom of a visualizer, filling from the left as it goes, and the
// next one under it. The rest of the picture stays clear.
Item {
  id: root
  property var words: null
  property bool running: false
  readonly property var lines: words ? words.lines : []
  readonly property bool synced: !!words && words.synced
  // Only words with times can be sung along to; without them nothing is shown, never a guess.
  readonly property int at: synced ? words.current : -1
  readonly property string line: at >= 0 && at < lines.length ? lines[at].text : ""
  readonly property int following: Lrc.after(lines, at)
  readonly property bool pause: synced && line === ""
  // 0 to 1 of the line. Whole where it cannot be told or nothing moves.
  property real sung: 1
  readonly property bool sweeping: synced && running && Skin.motion && visible && !pause
  function tell() { sung = !synced || !Skin.motion ? 1 : Lrc.sung(lines, at, words.now()) }
  onAtChanged: { tell(); if (Skin.motion && visible) arrive.restart() }
  onLinesChanged: tell()
  onSweepingChanged: tell()
  onVisibleChanged: tell()
  FrameAnimation { running: root.sweeping && root.sung < 1; onTriggered: root.tell() }

  // Always light words on a darkened floor, whatever the skin: a visualizer is a dark room.
  readonly property color floor_: Visuals.light(Skin.worn.list) < 0.03 ? Skin.worn.list : "#050508"
  readonly property color plain: "#f4f4f8"
  readonly property color bright: {
    var colors = Visuals.palette(Skin.worn), all = [String(Skin.worn.accent)].concat([colors.bars[9], colors.bars[13], colors.bars[4], colors.peak])
    function vivid(c) { var v = Visuals.rgb(c), most = Math.max(v[0], v[1], v[2]); return most ? (most - Math.min(v[0], v[1], v[2])) / most : 0 }
    // One that shines on the dark as it is; a skin with a pale screen has its own in the screen itself.
    var some = all.concat([colors.ground]).filter(function(c) { return vivid(c) > 0.35 })
    return some.filter(function(c) { return Visuals.contrast(c, String(floor_)) >= 7 })[0] || Visuals.seen(some[0] || "#ffd34d", String(floor_), 8)
  }
  readonly property real edge: Skin.wpx(14)
  readonly property real room: Math.max(20, width - 2 * edge)
  // As large as leaves the upper three quarters alone; smaller where the line needs a second row.
  readonly property int usual: Math.max(14, Math.min(120, Math.round(Math.min(height * 0.092, width / 17))))
  readonly property int size: {
    var wide = measure.advanceWidth, one = usual
    if (wide > room) one = Math.max(12, Math.floor(wide * 0.64 < room * 1.8 ? usual * 0.64 : usual * 0.64 * Math.sqrt(room * 1.8 / (wide * 0.64))))
    return one
  }
  // Two rows of about the same length, not one long one and a leftover.
  readonly property real across: {
    var wide = measure.advanceWidth * size / usual, rows = Math.ceil(wide / (room * 0.97))
    return rows < 2 ? room : Math.min(room, Math.ceil(wide / rows * 1.1 + size * 2.5))
  }
  readonly property int small: Math.max(11, Math.round(usual * 0.5))
  readonly property real foot: Math.round(Math.max(4, height * 0.022))
  readonly property real upper: Math.min(words_.y, next.y)
  TextMetrics { id: measure; font.family: Skin.family; font.bold: true; font.pixelSize: root.usual; text: root.line }

  Rectangle {
    width: parent.width
    height: Math.min(parent.height, (parent.height - root.upper) * 1.22)
    y: parent.height - height
    gradient: Gradient {
      GradientStop { position: 0; color: Qt.alpha(root.floor_, 0) }
      GradientStop { position: 0.35; color: Qt.alpha(root.floor_, 0.5) }
      GradientStop { position: 1; color: Qt.alpha(root.floor_, 0.86) }
    }
  }

  component Words: Text {
    width: root.across
    text: root.line
    font.family: Skin.family
    font.bold: true
    font.pixelSize: root.size
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.Wrap
    maximumLineCount: 3
    elide: Text.ElideRight
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
  }

  Item {
    id: words_
    visible: !root.pause && root.line !== ""
    x: Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    y: Math.round((next.y - height - Math.max(1, root.small * 0.12)) * Skin.dpr) / Skin.dpr + rise
    width: root.across
    height: body.implicitHeight
    property real rise: 0
    ParallelAnimation {
      id: arrive
      NumberAnimation { target: words_; property: "rise"; from: root.size * 0.35; to: 0; duration: 260; easing.type: Easing.OutCubic }
      NumberAnimation { target: words_; property: "opacity"; from: 0.2; to: 1; duration: 180 }
    }
    // A dark edge all round, two pixels to a large letter.
    Repeater {
      model: 8
      Words {
        required property int index
        readonly property real far: Math.max(1, Math.round(root.size / 18 * Skin.dpr) / Skin.dpr)
        x: [-1, 0, 1, -1, 1, -1, 0, 1][index] * far
        y: [-1, -1, -1, 0, 0, 1, 1, 1][index] * far
        color: root.floor_
        opacity: 0.8
      }
    }
    Words {
      id: body
      // Each row as it was laid out: where it starts and how long it is.
      property var rows: []
      property var laid: []
      Timer { id: told; interval: 0; onTriggered: body.rows = body.laid }
      color: root.plain
      onLineLaidOut: function(row) {
        if (row.number === 0) laid = []
        laid.push({ y: row.y, high: row.height, wide: row.implicitWidth })
        if (row.isLast) told.restart()
      }
    }
    // The part that has been sung, row after row.
    Repeater {
      model: body.rows
      Item {
        id: row
        required property int index
        required property var modelData
        readonly property real before: { var sum = 0; for (var i = 0; i < index; i++) sum += body.rows[i].wide; return sum }
        readonly property real whole: { var sum = 0; for (var i = 0; i < body.rows.length; i++) sum += body.rows[i].wide; return sum }
        x: Math.floor((root.across - modelData.wide) / 2) - 2
        y: modelData.y
        width: root.sung >= 1 ? modelData.wide + 6 : Math.max(0, Math.min(modelData.wide + 4, root.sung * whole - before + 2))
        height: modelData.high
        visible: width > 2
        clip: true
        Words { x: -row.x; y: -row.y; color: root.bright }
      }
    }
  }

  // A break in the singing: three dots that go with the drum.
  Row {
    id: dots
    visible: root.pause
    spacing: root.usual * 0.55
    x: Math.round((root.width - width) / 2)
    y: words_.y + words_.height / 2 - height / 2
    Repeater {
      model: 3
      Rectangle {
        required property int index
        width: Math.round(root.usual * 0.4)
        height: width
        radius: width / 2
        color: root.bright
        border.width: 1
        border.color: root.floor_
        scale: 0.7 + 0.6 * (index === 1 ? WinampAudio.kick : Math.max(WinampAudio.kick * 0.55, WinampAudio.snare * 0.8))
      }
    }
  }

  Text {
    id: next
    width: root.room
    x: root.edge
    y: Math.round((root.height - root.foot - height) * Skin.dpr) / Skin.dpr
    text: root.following >= 0 ? root.lines[root.following].text : " "
    color: root.plain
    opacity: 0.66
    style: Text.Outline
    styleColor: root.floor_
    font.family: Skin.family
    font.pixelSize: root.small
    horizontalAlignment: Text.AlignHCenter
    maximumLineCount: 1
    elide: Text.ElideRight
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
  }
}
