import QtQuick
import "."

// VISUALIZER / LYRICS: one wide screen for both. All the words, the line being sung over a
// visualizer, or the visualizer alone; the strip below chooses.
WinampFrame {
  id: root
  property var model: null
  readonly property var words: model ? model.words : null
  readonly property bool full: !!model && model.stageFull
  // "lyrics", "lyrics-vis" (karaoke) or "vis", and which picture is behind.
  // `wish` is what was picked and stays picked; `mode` is what this song can give of it.
  readonly property string wish: Skin.winampStageMode
  readonly property bool canRead: !!words && words.some
  readonly property bool canSing: !!words && words.sung
  readonly property string mode: wish === "lyrics" ? (canRead ? wish : "vis")
    : wish === "lyrics-vis" ? (canSing ? wish : "vis") : "vis"
  function can(name) { return name === "lyrics" ? canRead : name === "lyrics-vis" ? canSing : true }
  // Why a key is grey.
  function why(name) {
    if (can(name) || !words) return ""
    if (words.status === "none" && !(model && model.title)) return "Nothing is playing"
    return ({ plain: "No synced timing for this track", instrumental: "Instrumental", none: "No lyrics for this track", missing: "Synced lyrics need Omasing", error: "The lyrics could not be loaded" })[words.status] || "Looking for the lyrics"
  }
  readonly property string picture: Skin.winampStageVis
  readonly property bool sung: mode !== "vis"
  readonly property bool pictured: mode !== "lyrics"
  readonly property var modes: [["lyrics", "LYRICS"], ["lyrics-vis", "KARAOKE"], ["vis", "VISUAL"]]
  readonly property var pictures: [["milkdrop", "MILKDROP"], ["horizon", "HORIZON"], ["spectrum", "SPECTRUM"], ["wire", "3D WIRE"], ["scope", "SCOPE"], ["rain", "RAIN"]]
  readonly property int at: Math.max(0, pictures.findIndex(function(one) { return one[0] === picture }))
  readonly property alias view: view
  readonly property alias visual: visual
  readonly property alias karaoke: karaoke
  // In the rack the frame has no other place to double-click.
  property bool loose: false
  signal fullClicked()
  function pick(name) { Skin.setWinamp({ winampStageMode: name }) }
  // Another picture stays behind the words; from the words alone it comes in under them.
  function show(name) { Skin.setWinamp({ winampStageVis: name, winampStageMode: mode === "lyrics" ? (canSing ? "lyrics-vis" : "vis") : wish }) }
  function turn(way) { show(pictures[(at + (pictured ? way : 0) + pictures.length) % pictures.length][0]) }
  function choose(from, all) {
    model.openMenu(from, function() {
      var list = pictures.map(function(one) { return { text: one[1], on: root.pictured && root.picture === one[0], act: function() { root.show(one[0]) } } })
      return all ? modes.map(function(one) { return { text: one[1], on: root.mode === one[0], off: !root.can(one[0]), act: function() { root.pick(one[0]) } } }).concat(list) : list
    })
  }

  shaded: Skin.winampShadeStage
  title: Skin.pack && Skin.pack.stageTitle === true && width >= 240 * unit ? "title-stage" : ""
  plate: "VISUALIZER / LYRICS"
  strip: sung && words && words.line ? words.line : pictured ? pictures[at][1] : "LYRICS"

  MouseArea {
    anchors.fill: parent
    enabled: !root.loose
    z: -1
    onDoubleClicked: function(mouse) { if (root.shaded || mouse.y < root.head) root.shadeClicked(); else root.fullClicked() }
  }

  Item {
    id: inside
    visible: !root.shaded
    x: root.rail
    y: root.head
    width: root.width - 2 * root.rail
    height: root.height - root.head - root.foot
    clip: true

    Item {
      id: screen
      width: parent.width
      height: Math.max(0, controls.y - Skin.wpx(3))

      WinampVisual {
        id: visual
        visible: inside.visible && root.visible && root.pictured
        anchors.fill: parent
        mode: root.picture
        playing: !!root.model && root.model.active && root.model.playing
      }

      WinampKaraoke {
        id: karaoke
        visible: inside.visible && root.mode === "lyrics-vis" && synced && lines.length > 0
        anchors.fill: parent
        words: root.words
        running: !!root.model && root.model.playing
      }

      Flickable {
        id: view
        readonly property var lines: root.words ? root.words.lines : []
        readonly property int size: Math.max(13, Math.min(40, Math.round(Math.min(screen.height / 13, screen.width / 24))))
        readonly property real gap: Skin.wpx(5)
        readonly property real most: Math.max(0, contentHeight - height)
        // Scrolled by hand: leave it there for a while before going along again.
        property bool astray: false
        visible: root.mode === "lyrics" && lines.length > 0
        anchors.fill: parent
        anchors.leftMargin: Skin.wpx(12)
        anchors.rightMargin: Skin.wpx(12)
        clip: true
        interactive: false
        contentHeight: column.height
        function goal() {
          if (!root.words || !root.words.synced) return contentY
          var line = rows.itemAt(Math.max(0, root.words.current))
          return line ? Math.round(Math.max(0, Math.min(most, column.y + line.y + line.height / 2 - height / 2)) * Skin.dpr) / Skin.dpr : 0
        }
        function follow(soft) {
          if (astray && root.words && root.words.synced) return
          glide.stop()
          var to = goal()
          if (Math.abs(to - contentY) < 0.5) return
          if (!soft || !Skin.motion || !visible) { contentY = to; return }
          glide.to = to
          glide.start()
        }
        onContentHeightChanged: settle.restart()
        onHeightChanged: settle.restart()
        onVisibleChanged: settle.restart()
        onLinesChanged: { astray = false; glide.stop(); contentY = 0; settle.restart() }
        Timer { id: settle; interval: 0; onTriggered: { view.contentY = Math.max(0, Math.min(view.most, view.contentY)); view.follow(false) } }
        Timer { id: back; interval: 4000; onTriggered: { view.astray = false; view.follow(true) } }
        NumberAnimation { id: glide; target: view; property: "contentY"; duration: 420; easing.type: Easing.OutCubic }
        Connections { target: root.words; function onCurrentChanged() { view.follow(true) } }
        WinampScroll { list: view; onMoved: { glide.stop(); view.astray = true; back.restart() } }
        Column {
          id: column
          // Room above and below, so the first and the last line can stand in the middle too.
          topPadding: root.words && root.words.synced ? Math.round(view.height / 2) : Skin.wpx(10)
          bottomPadding: topPadding
          width: view.width
          Repeater {
            id: rows
            model: view.lines
            Item {
              id: row
              required property int index
              required property var modelData
              readonly property bool timed: modelData.time >= 0
              readonly property bool now: timed && !!root.words && root.words.current === index
              width: column.width
              height: Math.round((line.implicitHeight + 2 * view.gap) * Skin.dpr) / Skin.dpr
              Text {
                id: line
                y: view.gap
                width: parent.width
                leftPadding: Skin.wpx(6)
                rightPadding: Skin.wpx(6)
                text: row.modelData.text !== "" ? row.modelData.text : row.timed ? "\u00b7 \u00b7 \u00b7" : " "
                color: row.now ? Skin.worn.accent : row.timed ? (area.containsMouse ? Skin.worn.ink : Skin.worn.dim) : Skin.worn.ink
                font.family: Skin.family
                font.bold: row.timed
                font.pixelSize: Skin.wfont(row.timed ? view.size : Math.min(18, view.size))
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
              }
              MouseArea {
                id: area
                enabled: row.timed
                width: Math.min(parent.width, Math.ceil(line.contentWidth) + Skin.wpx(20))
                height: parent.height
                x: (parent.width - width) / 2
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: row.modelData.text
                onClicked: { view.astray = false; back.stop(); root.words.seekTo(row.index) }
              }
            }
          }
        }
      }

      Rectangle {
        visible: notice.visible && root.pictured
        width: parent.width
        height: Math.min(parent.height, notice.height + Skin.wpx(34))
        y: parent.height - height
        gradient: Gradient {
          GradientStop { position: 0; color: Qt.alpha(karaoke.floor_, 0) }
          GradientStop { position: 1; color: Qt.alpha(karaoke.floor_, 0.86) }
        }
      }
      Column {
        id: notice
        readonly property string status: root.words ? root.words.status : "none"
        visible: root.sung && !view.visible && !karaoke.visible
        anchors.horizontalCenter: parent.horizontalCenter
        // Out of the way of a picture, along the bottom.
        y: Math.round(root.pictured ? parent.height - height - Skin.wpx(6) : (parent.height - height) / 2)
        width: parent.width - Skin.wpx(24)
        spacing: Skin.wpx(8)
        Item {
          width: parent.width
          height: said.implicitHeight + Skin.wpx(8)
          Text {
            id: said
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: root.pictured ? karaoke.plain : Skin.worn.ink
            style: root.pictured ? Text.Outline : Text.Normal
            styleColor: karaoke.floor_
            font.family: Skin.family
            font.pixelSize: Skin.wfont(14)
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
            text: ({ loading: "Looking for the lyrics\u2026", instrumental: "This one is instrumental", missing: "Install Omasing for synced lyrics", error: "The lyrics could not be loaded" })[notice.status]
              || (root.model && root.model.title ? "No lyrics found for this track" : "Play a song to see its lyrics")
          }
        }
        WinampKey {
          id: help
          anchors.horizontalCenter: parent.horizontalCenter
          visible: notice.status === "error" || notice.status === "missing" && !!root.model.service && root.model.service.lyricsAvailable
          height: Skin.wpx(28)
          unit: root.unit
          label: notice.status === "error" ? "TRY AGAIN" : "INSTALL..."
          onClicked: notice.status === "error" ? root.words.again() : root.model.installLyrics()
        }
      }
    }

    // What it shows, on the left; which picture, in the middle; FULL on the right.
    Item {
      id: controls
      readonly property real thin: root.px(1)
      readonly property real wide: Skin.wpx(12)
      readonly property real space: width - large.width - wide
      width: parent.width
      height: Math.max(root.px(16), Skin.wpx(26))
      y: parent.height - height
      Rectangle { anchors.fill: parent; color: Skin.worn.list }
      Item {
        visible: false
        Row { id: long; Repeater { model: root.modes; WinampWord { required property var modelData; unit: root.unit; text: modelData[1] } } }
        Row { id: six; Repeater { model: root.pictures; WinampWord { required property var modelData; unit: root.unit; text: modelData[1] } } }
        WinampWord { id: longest; unit: root.unit; text: "SPECTRUM" }
      }
      // The six side by side when they fit; else the one shown between two arrows; else a single key for everything.
      readonly property real first: long.width + 3 * Skin.wpx(18) + 2 * thin
      readonly property real second: longest.width + Skin.wpx(18) + 2 * (Skin.wpx(26) + thin)
      readonly property int level: first + wide + six.width + 6 * Skin.wpx(18) + 5 * thin <= space ? 2 : first + wide + second <= space ? 1 : 0
      component Tab: WinampKey {
        width: Math.ceil(implicitWidth + Skin.wpx(2))
        height: controls.height
        unit: root.unit
        toggle: true
      }
      component Turn: WinampKey {
        id: arrow
        property bool forward: false
        width: Skin.wpx(26)
        height: controls.height
        unit: root.unit
        hint: forward ? "Next visualizer" : "Visualizer before"
        onClicked: root.turn(forward ? 1 : -1)
        WinampChevron { forward: arrow.forward; unit: root.unit; color: arrow.ink; x: Math.round((arrow.width - width) / 2 * Skin.dpr) / Skin.dpr; y: Math.round((arrow.height - height) / 2 * Skin.dpr) / Skin.dpr }
      }
      Row {
        id: which
        visible: controls.level > 0
        spacing: controls.thin
        // A grey key takes no pointer of its own, so the row tells why it is grey, in MAIN's title line.
        HoverHandler {
          id: over
          readonly property string words: {
            if (!hovered) return ""
            for (var i = 0; i < tabs.count; i++) { var one = tabs.itemAt(i); if (one && point.position.x >= one.x && point.position.x < one.x + one.width) return root.why(root.modes[i][0]) }
            return ""
          }
          onWordsChanged: if (root.model && root.model.hint !== undefined) root.model.hint = words
        }
        Repeater {
          id: tabs
          model: root.modes
          Tab {
            required property var modelData
            enabled: root.can(modelData[0])
            lit: root.mode === modelData[0]
            label: modelData[1]
            hint: root.why(modelData[0]) || ({ lyrics: "All the words", "lyrics-vis": "The line being sung, over the visualizer", vis: "The visualizer alone" })[modelData[0]]
            onClicked: root.pick(modelData[0])
          }
        }
      }
      Row {
        visible: controls.level === 2
        x: which.width + controls.wide
        spacing: controls.thin
        Repeater {
          model: root.pictures
          Tab {
            required property var modelData
            lit: root.pictured && root.picture === modelData[0]
            label: modelData[1]
            onClicked: root.show(modelData[0])
          }
        }
      }
      Row {
        visible: controls.level < 2
        x: controls.level === 1 ? which.width + controls.wide : 0
        spacing: controls.thin
        Turn {}
        Tab {
          id: chosen
          width: controls.level === 1 ? Math.ceil(longest.width + Skin.wpx(18)) : Math.max(Skin.wpx(40), Math.min(Math.ceil(longest.width + Skin.wpx(18)), controls.space - 2 * (Skin.wpx(26) + controls.thin)))
          lit: root.pictured
          label: root.pictured || controls.level === 1 ? root.pictures[root.at][1] : "LYRICS"
          hint: controls.level ? "Choose a visualizer" : "Choose what it shows"
          onClicked: root.choose(chosen, controls.level === 0)
        }
        Turn { forward: true }
      }
      WinampKey { id: large; x: parent.width - width; width: Math.ceil(implicitWidth); height: parent.height; unit: root.unit; toggle: true; lit: root.full; label: "FULL"; hint: root.full ? "Back to a window" : "Fill the screen"; onClicked: root.fullClicked() }
    }
  }
}
