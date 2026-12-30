import QtQuick
import "."

// Pixel-exact 275x116 Winamp 2.x Main Window rendered at exact Webamp/Winamp coordinates.
// Keeps MAIN.BMP and TITLEBAR.BMP unbroken so any third-party .wsz artwork renders with zero distortion.
Item {
  id: root
  property real unit: Skin.artUnit
  property bool playing: false
  // The song can be heard, too: until then the lamp and the spectrum wait.
  property bool dancing: playing
  property bool hasTrack: false
  property real progress: 0
  property int elapsedMs: 0
  property real volume: 0.5
  property bool shuffleOn: false
  property string repeatMode: "off" // "off", "context", "track"
  property string marqueeText: ""
  property bool showTitleKeys: true
  property bool plActive: false
  property bool eqActive: false
  // Rolled up: titlebar.bmp's own 14-pixel strip, with its own small keys and seek bar.
  property bool shaded: false
  // Words that take the song title's place for a moment.
  property string note: ""
  // What is being waited for, as long as it takes. Dots run behind it.
  property string busy: ""
  property int dots: 2
  Timer { interval: 350; repeat: true; running: root.busy !== "" && root.visible && Skin.motion; onTriggered: root.dots = (root.dots + 1) % 3 }
  property string kbps: "320"
  property string khz: "44"
  property bool mini: false
  // High-contrast LED ink against a #000000 bezel so dark-accent skins (e.g. #000000 or navy) never draw invisible badges.
  readonly property color ledInk: {
    var raw = Skin.worn && (Skin.worn.ledOn || Skin.worn.accent) ? Qt.color(Skin.worn.ledOn || Skin.worn.accent) : Qt.color("#00ff00")
    var lum = 0.2126 * raw.r + 0.7152 * raw.g + 0.0722 * raw.b
    if (lum >= 0.35) return raw
    if (Math.max(raw.r, raw.g, raw.b) < 0.08) return Qt.color("#ffffff")
    return Qt.rgba(raw.r + (1 - raw.r) * 0.72, raw.g + (1 - raw.g) * 0.72, raw.b + (1 - raw.b) * 0.72, 1)
  }

  property string hoverLabel: ""
  // The same from another window.
  property string hint: ""
  property string shownNote: ""
  property int noteTick: 0
  function showNote(raw) {
    var c = cleanNote(raw)
    shownNote = c
    if (c !== "") { hoverLabel = ""; noteExpire.restart() }
    else noteExpire.stop()
  }
  function cleanNote(raw) {
    var s = String(raw || "").trim()
    if (!s) return ""
    var idx = s.indexOf("{")
    if (idx >= 0) {
      try {
        var obj = JSON.parse(s.slice(idx))
        var msg = obj && obj.error && obj.error.message ? String(obj.error.message) : ""
        if (msg) s = msg
      } catch (e) {}
    }
    if (/restriction violated/i.test(s)) return "NOT ALLOWED ON THIS TRACK"
    if (/no active device/i.test(s)) return "NO ACTIVE DEVICE"
    return s.replace(/^Player command failed:\s*/i, "").trim()
  }
  onNoteChanged: showNote(note)
  onNoteTickChanged: if (note !== "") showNote(note)
  Timer {
    id: noteExpire
    interval: 3500
    repeat: false
    onTriggered: root.shownNote = ""
  }

  signal prevClicked()
  signal playClicked()
  signal pauseClicked()
  signal stopClicked()
  signal nextClicked()
  signal ejectClicked()
  signal shuffleClicked()
  signal repeatClicked()
  signal eqClicked()
  signal plClicked()
  signal seekMoved(real fraction)
  signal volumeMoved(real fraction)
  signal closeClicked()
  signal shadeClicked()
  signal wheelTurned(int way)

  readonly property string cursorRole: shaded ? "wsnormal" : "normal"
  implicitWidth: Math.round(275 * unit * Skin.dpr) / Skin.dpr
  implicitHeight: Math.round((shaded ? 14 : 116) * unit * Skin.dpr) / Skin.dpr
  width: implicitWidth
  height: implicitHeight

  readonly property int totalSec: Math.max(0, Math.floor(elapsedMs / 1000))
  readonly property int mins: Math.min(99, Math.floor(totalSec / 60))
  readonly property int secs: totalSec % 60
  property bool seeking: false
  property real seekAt: 0
  readonly property real shownProgress: seeking ? seekAt : Math.max(0, Math.min(1, progress))
  property bool turning: false
  property real turnAt: 0
  readonly property real shownVolume: turning ? turnAt : Math.max(0, Math.min(1, volume))
  readonly property int volFrame: Math.max(0, Math.min(27, Math.round(shownVolume * 27)))
  readonly property int playStateIndex: dancing ? 0 : (hasTrack ? 1 : 2)

  Loader {
    anchors.fill: parent
    active: !root.shaded
    sourceComponent: whole
  }
  Loader {
    anchors.fill: parent
    active: root.shaded
    sourceComponent: strip
  }

  Component {
    id: whole
    Item {
      // 1. Whole unbroken MAIN.BMP background (275x116)
      Image {
        anchors.fill: parent
        source: Skin.wszDeck ? Skin.modeArt("w-main") : ""
        smooth: false
        fillMode: Image.Stretch
      }

      // 2. Whole unbroken TITLEBAR.BMP active bar (0, 0, 275x14)
      Image {
        x: 0; y: 0
        width: 275 * root.unit
        height: 14 * root.unit
        source: Skin.wszDeck ? Skin.modeArt("w-titlebar") : ""
        smooth: false
        fillMode: Image.Stretch
      }

      // Places with a pointer of their own.
      Item { readonly property string cursorRole: "titlebar"; width: 275 * root.unit; height: 14 * root.unit }
      Item { readonly property string cursorRole: "mainmenu"; x: 6 * root.unit; y: 3 * root.unit; width: 9 * root.unit; height: 9 * root.unit }
      Item { readonly property string cursorRole: "volbal"; x: 177 * root.unit; y: 57 * root.unit; width: 38 * root.unit; height: 13 * root.unit }

      // Titlebar window keys: min (244,3), shade (254,3), close (264,3)
      Repeater {
        model: root.showTitleKeys ? [
          { key: "min",   ax: 244, act: 0, tip: "MINIMIZE" },
          { key: "shade", ax: 254, act: 1, tip: "WINDOWSHADE" },
          { key: "close", ax: 264, act: 0, tip: "CLOSE" }
        ] : []
        delegate: MouseArea {
          required property var modelData
          readonly property string cursorRole: modelData.key === "shade" ? "winbut" : modelData.key
          x: modelData.ax * root.unit
          y: 3 * root.unit
          width: 9 * root.unit
          height: 9 * root.unit
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: root.hoverLabel = modelData.tip
          onExited: if (root.hoverLabel === modelData.tip) root.hoverLabel = ""
          onClicked: modelData.act === 1 ? root.shadeClicked() : root.closeClicked()
          Image {
            anchors.fill: parent
            visible: parent.pressed
            source: Skin.wszDeck ? Skin.modeArt("w-" + modelData.key + "-down") : ""
            smooth: false
            fillMode: Image.Stretch
          }
        }
      }

      // 3. Play/Pause/Stop indicator (26, 28, 9x9) from PLAYPAUS.BMP
      Item {
        x: 26 * root.unit
        y: 28 * root.unit
        width: 9 * root.unit
        height: 9 * root.unit
        clip: true
        Image {
          x: -(root.playStateIndex * 9) * root.unit
          y: 0
          width: 27 * root.unit
          height: 9 * root.unit
          source: Skin.wszDeck ? Skin.modeArt("w-playpaus") : ""
          smooth: false
          fillMode: Image.Stretch
        }
      }

      // 4. Elapsed time digits MM:SS (NUMBERS.BMP 9x13 each at exact Webamp coords: 48, 60, 78, 90; y=26)
      Repeater {
        model: [
          { ax: 48, d: Math.floor(root.mins / 10) },
          { ax: 60, d: root.mins % 10 },
          { ax: 78, d: Math.floor(root.secs / 10) },
          { ax: 90, d: root.secs % 10 }
        ]
        delegate: Item {
          required property var modelData
          visible: root.hasTrack || root.playing
          x: modelData.ax * root.unit
          y: 26 * root.unit
          width: 9 * root.unit
          height: 13 * root.unit
          clip: true
          Image {
            x: -(modelData.d * 9) * root.unit
            y: 0
            width: 90 * root.unit
            height: 13 * root.unit
            source: Skin.wszDeck ? Skin.modeArt("w-numbers") : ""
            smooth: false
            fillMode: Image.Stretch
          }
        }
      }

      // 5. Spectrum (24, 43, 76x16)
      WinampBars {
        x: 24 * root.unit
        y: 43 * root.unit
        unit: root.unit
        visible: root.playing || root.hasTrack
        playing: root.dancing
        opacity: root.playing ? 1 : 0.45
      }

      // 6. Scrolling song title marquee (111, 27, 154x7 — opaque TEXT.BMP background covers any MAIN.BMP placeholder)
      Item {
        id: mqClip
        readonly property string cursorRole: "songname"
        x: 111 * root.unit
        y: 27 * root.unit
        width: 154 * root.unit
        height: 7 * root.unit
        clip: true
        readonly property string labelStr: root.hoverLabel || root.hint || root.shownNote || (root.busy ? root.busy + "...".slice(0, root.dots + 1) : "") || root.marqueeText || "OMAMP"
        readonly property real gap: 20 * root.unit
        readonly property bool overflows: mqPrimary.implicitWidth > width + 2
        property real scrollX: 0

        Rectangle {
          anchors.fill: parent
          color: Skin.worn.mqBg || "#000000"
        }

        // It moves a dot and a half at a time, as the program did.
        property int waited: 0
        onLabelStrChanged: { scrollX = 0; waited = 0 }
        Timer {
          interval: 83
          repeat: true
          running: mqClip.overflows && root.visible && Skin.motion
          onTriggered: {
            if (mqClip.waited < 22) { mqClip.waited++; return }
            var next = mqClip.scrollX + 1.5
            if (next * root.unit >= mqPrimary.implicitWidth + mqClip.gap) { next = 0; mqClip.waited = 0 }
            mqClip.scrollX = next
          }
        }

        Text {
          id: mqPrimary
          x: -Math.round(mqClip.scrollX) * root.unit
          y: Math.round((mqClip.height - implicitHeight) / 2 * Skin.dpr) / Skin.dpr
          text: mqClip.labelStr
          color: Skin.worn.mqInk || Skin.worn.ink
          font.family: Skin.keyFamily || Skin.family
          font.pixelSize: Math.max(1, Math.round(8 * root.unit))
          font.hintingPreference: Font.PreferNoHinting
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
        }
        Text {
          visible: mqClip.overflows && mqClip.scrollX > 0
          x: mqPrimary.x + Math.ceil((mqPrimary.implicitWidth + mqClip.gap) * Skin.dpr) / Skin.dpr
          y: mqPrimary.y
          text: mqPrimary.text
          color: mqPrimary.color
          font: mqPrimary.font
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
        }
      }

      // 7. Bitrate (111, 43, 15x7) and Sample Rate (156, 43, 10x7)
      Rectangle {
        x: 111 * root.unit
        y: 43 * root.unit
        width: 15 * root.unit
        height: 7 * root.unit
        visible: root.hasTrack || root.playing
        color: Skin.worn.mqBg || "#000000"
        Text {
          anchors.verticalCenter: parent.verticalCenter
          // As the program wrote four digits in room for three.
          text: Number(root.kbps) > 999 ? Math.floor(Number(root.kbps) / 100) + "H" : root.kbps
          color: Skin.worn.mqInk || Skin.worn.ink
          font.family: Skin.keyFamily || Skin.family
          font.pixelSize: Math.max(1, Math.round(8 * root.unit))
          font.hintingPreference: Font.PreferNoHinting
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
        }
      }
      Rectangle {
        x: 156 * root.unit
        y: 43 * root.unit
        width: 10 * root.unit
        height: 7 * root.unit
        visible: root.hasTrack || root.playing
        color: Skin.worn.mqBg || "#000000"
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: root.khz
          color: Skin.worn.mqInk || Skin.worn.ink
          font.family: Skin.keyFamily || Skin.family
          font.pixelSize: Math.max(1, Math.round(8 * root.unit))
          font.hintingPreference: Font.PreferNoHinting
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
        }
      }

      // 8. Mono (212, 41, 27x12) & Stereo (239, 41, 29x12) from MONOSTER.BMP
      Image {
        x: 212 * root.unit
        y: 41 * root.unit
        width: 27 * root.unit
        height: 12 * root.unit
        source: Skin.wszDeck ? Skin.modeArt("w-mono") : ""
        smooth: false
        fillMode: Image.Stretch
      }
      Image {
        x: 239 * root.unit
        y: 41 * root.unit
        width: 29 * root.unit
        height: 12 * root.unit
        source: Skin.wszDeck ? Skin.modeArt("w-stereo") : ""
        smooth: false
        fillMode: Image.Stretch
      }

      // 9. Volume slider (107, 57, 68x13) with 28-frame VOLUME.BMP + 14x11 thumb
      Item {
        id: volBox
        readonly property string cursorRole: "volbal"
        x: 107 * root.unit
        y: 57 * root.unit
        width: 68 * root.unit
        height: 13 * root.unit
        clip: true
        Image {
          x: 0
          y: -(root.volFrame * 15) * root.unit
          width: 68 * root.unit
          height: 420 * root.unit
          source: Skin.wszDeck ? Skin.modeArt("w-volstrip") : ""
          smooth: false
          fillMode: Image.Stretch
        }
        Image {
          x: Math.round(root.shownVolume * (65 - 14)) * root.unit
          y: 1 * root.unit
          width: 14 * root.unit
          height: 11 * root.unit
          source: Skin.wszDeck ? Skin.modeArt(root.turning ? "orbdown" : "orb") : ""
          smooth: false
          fillMode: Image.Stretch
        }
        MouseArea {
          id: volArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          function updateAt(mx) {
            var travel = Math.max(1, (65 - 14) * root.unit)
            var f = Math.max(0, Math.min(1, (mx - 7 * root.unit) / travel))
            root.turnAt = f
            root.hoverLabel = "VOLUME: " + Math.round(f * 100) + "%"
            root.volumeMoved(f)
          }
          onEntered: root.hoverLabel = "VOLUME: " + Math.round(root.shownVolume * 100) + "%"
          onExited: if (!pressed) root.hoverLabel = ""
          onPressed: function(e) { updateAt(e.x); root.turning = true }
          onReleased: { root.turning = false; if (!containsMouse) root.hoverLabel = "" }
          onCanceled: { root.turning = false; root.hoverLabel = "" }
          onPositionChanged: function(e) { if (pressed) updateAt(e.x) }
        }
      }

      // The balance stays in the middle: Spotify has none to set.
      WinampArt { art: "w-balance"; unit: root.unit; x: 177 * root.unit; y: 57 * root.unit }

      // 10. EQ (219, 58, 23x12) & PL (242, 58, 23x12) from SHUFREP.BMP
      MouseArea {
        id: eqArea
        x: 219 * root.unit
        y: 58 * root.unit
        width: 23 * root.unit
        height: 12 * root.unit
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        readonly property string tip: root.mini ? "OPEN EQUALIZER" : ("EQUALIZER: " + (root.eqActive ? "ON" : "OFF"))
        onEntered: root.hoverLabel = tip
        onExited: root.hoverLabel = ""
        onTipChanged: if (containsMouse && root.shownNote === "") root.hoverLabel = tip
        onClicked: root.eqClicked()
        Image {
          anchors.fill: parent
          source: Skin.wszDeck ? Skin.modeArt("t-eq" + (root.eqActive ? "-on" : "") + (parent.pressed ? "-down" : "")) : ""
          smooth: false
          fillMode: Image.Stretch
        }
        Rectangle {
          visible: root.eqActive
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          anchors.leftMargin: 2 * root.unit; anchors.rightMargin: 2 * root.unit
          height: Math.max(2, Math.round(2 * root.unit))
          color: "#000000"
          opacity: 0.7
          Rectangle {
            anchors.fill: parent
            anchors.margins: 0.5
            color: root.ledInk
          }
        }
        Rectangle {
          visible: eqArea.containsMouse
          anchors.fill: parent
          color: "transparent"
          border.width: Math.max(1, Math.round(root.unit * 0.75))
          border.color: Skin.worn.accent || "#ffffff"
          opacity: 0.85
        }
      }
      MouseArea {
        id: plArea
        x: 242 * root.unit
        y: 58 * root.unit
        width: 23 * root.unit
        height: 12 * root.unit
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        readonly property string tip: root.mini ? "OPEN FULL PLAYER" : ("PLAYLIST: " + (root.plActive ? "ON" : "OFF"))
        onEntered: root.hoverLabel = tip
        onExited: root.hoverLabel = ""
        onTipChanged: if (containsMouse && root.shownNote === "") root.hoverLabel = tip
        onClicked: root.plClicked()
        Image {
          anchors.fill: parent
          source: Skin.wszDeck ? Skin.modeArt("t-pl" + (root.plActive ? "-on" : "") + (parent.pressed ? "-down" : "")) : ""
          smooth: false
          fillMode: Image.Stretch
        }
        Rectangle {
          visible: root.plActive
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          anchors.leftMargin: 2 * root.unit; anchors.rightMargin: 2 * root.unit
          height: Math.max(2, Math.round(2 * root.unit))
          color: "#000000"
          opacity: 0.7
          Rectangle {
            anchors.fill: parent
            anchors.margins: 0.5
            color: root.ledInk
          }
        }
        Rectangle {
          visible: plArea.containsMouse
          anchors.fill: parent
          color: "transparent"
          border.width: Math.max(1, Math.round(root.unit * 0.75))
          border.color: Skin.worn.accent || "#ffffff"
          opacity: 0.85
        }
      }

      // 11. Position / Seek bar (16, 72, 248x10) from POSBAR.BMP + 29x10 thumb
      Item {
        id: seekBox
        readonly property string cursorRole: "posbar"
        x: 16 * root.unit
        y: 72 * root.unit
        width: 248 * root.unit
        height: 10 * root.unit
        Image {
          anchors.fill: parent
          source: Skin.wszDeck ? Skin.modeArt("seek") : ""
          smooth: false
          fillMode: Image.Stretch
        }
        Image {
          visible: root.hasTrack || root.playing
          x: Math.round(root.shownProgress * (248 - 29)) * root.unit
          y: 0
          width: 29 * root.unit
          height: 10 * root.unit
          source: Skin.wszDeck ? Skin.modeArt(root.seeking ? "knobdown" : "knob") : ""
          smooth: false
          fillMode: Image.Stretch
        }
        MouseArea {
          id: seekArea
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          function calc(mx) {
            var travel = Math.max(1, (248 - 29) * root.unit)
            return Math.max(0, Math.min(1, (mx - 14.5 * root.unit) / travel))
          }
          onPressed: function(e) { root.seekAt = calc(e.x); root.seeking = true }
          onPositionChanged: function(e) { if (pressed) root.seekAt = calc(e.x) }
          onReleased: function(e) { root.seekAt = calc(e.x); root.seekMoved(root.seekAt); root.seeking = false }
          onCanceled: root.seeking = false
        }
      }

      // 12. Transport buttons (CBUTTONS.BMP): prev(16), play(39), pause(62), stop(85), next(108) at y=88; eject(136,89)
      Repeater {
        model: [
          { key: "prev",  ax: 16,  ay: 88, aw: 23, ah: 18, tip: "PREVIOUS" },
          { key: "play",  ax: 39,  ay: 88, aw: 23, ah: 18, tip: "PLAY" },
          { key: "pause", ax: 62,  ay: 88, aw: 23, ah: 18, tip: "PAUSE" },
          { key: "stop",  ax: 85,  ay: 88, aw: 23, ah: 18, tip: "STOP" },
          { key: "next",  ax: 108, ay: 88, aw: 22, ah: 18, tip: "NEXT" },
          { key: "eject", ax: 136, ay: 89, aw: 22, ah: 16, tip: "OPEN SEARCH" }
        ]
        delegate: MouseArea {
          id: btnArea
          required property var modelData
          x: modelData.ax * root.unit
          y: modelData.ay * root.unit
          width: modelData.aw * root.unit
          height: modelData.ah * root.unit
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: root.hoverLabel = modelData.tip
          onExited: if (root.hoverLabel === modelData.tip) root.hoverLabel = ""
          onClicked: root.press(modelData.key)
          Image {
            anchors.fill: parent
            source: Skin.wszDeck ? Skin.modeArt("t-" + modelData.key + (parent.pressed ? "-down" : "")) : ""
            smooth: false
            fillMode: Image.Stretch
          }
          Rectangle {
            visible: btnArea.containsMouse
            anchors.fill: parent
            color: "transparent"
            border.width: Math.max(1, Math.round(root.unit * 0.75))
            border.color: Skin.worn.accent || "#ffffff"
            opacity: 0.75
          }
        }
      }

      // 13. Shuffle (164, 89, 47x15) & Repeat (210, 89, 28x15) from SHUFREP.BMP
      MouseArea {
        id: shufArea
        x: 164 * root.unit
        y: 89 * root.unit
        width: 47 * root.unit
        height: 15 * root.unit
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        readonly property string tip: "SHUFFLE: " + (root.shuffleOn ? "ON" : "OFF")
        onEntered: root.hoverLabel = tip
        onExited: root.hoverLabel = ""
        onTipChanged: if (containsMouse && root.shownNote === "") root.hoverLabel = tip
        onClicked: {
          root.shuffleClicked()
          root.hoverLabel = tip
        }
        Image {
          anchors.fill: parent
          source: Skin.wszDeck ? Skin.modeArt("t-shuffle" + (root.shuffleOn ? "-on" : "") + (parent.pressed ? "-down" : "")) : ""
          smooth: false
          fillMode: Image.Stretch
        }
        // Guaranteed active hardware LED bar (works even when third-party SHUFREP.BMP has 0 diff between off & on).
        Rectangle {
          visible: root.shuffleOn
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          anchors.leftMargin: 3 * root.unit; anchors.rightMargin: 3 * root.unit
          height: Math.max(2, Math.round(2 * root.unit))
          color: "#000000"
          opacity: 0.75
          Rectangle {
            anchors.fill: parent
            anchors.margins: 0.5
            color: root.ledInk
          }
        }
        Rectangle {
          visible: shufArea.containsMouse
          anchors.fill: parent
          color: "transparent"
          border.width: Math.max(1, Math.round(root.unit * 0.75))
          border.color: Skin.worn.accent || "#ffffff"
          opacity: 0.85
        }
      }
      MouseArea {
        id: repArea
        x: 210 * root.unit
        y: 89 * root.unit
        width: 28 * root.unit
        height: 15 * root.unit
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        readonly property string tip: "REPEAT: " + (root.repeatMode === "track" ? "ONE" : root.repeatMode === "context" ? "ALL" : "OFF")
        onEntered: root.hoverLabel = tip
        onExited: root.hoverLabel = ""
        onTipChanged: if (containsMouse && root.shownNote === "") root.hoverLabel = tip
        onClicked: {
          root.repeatClicked()
          root.hoverLabel = tip
        }
        Image {
          anchors.fill: parent
          readonly property string rKey: root.repeatMode === "track" ? "t-repeat1" : "t-repeat"
          readonly property bool rOn: root.repeatMode !== "off"
          source: Skin.wszDeck ? Skin.modeArt(rKey + (rOn ? "-on" : "") + (parent.pressed ? "-down" : "")) : ""
          smooth: false
          fillMode: Image.Stretch
        }
        Rectangle {
          visible: root.repeatMode !== "off"
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          anchors.leftMargin: 2 * root.unit; anchors.rightMargin: 2 * root.unit
          height: Math.max(2, Math.round(2 * root.unit))
          color: "#000000"
          opacity: 0.75
          Rectangle {
            anchors.fill: parent
            anchors.margins: 0.5
            color: root.ledInk
          }
        }
        // Unmistakable "1" badge for Repeat Track across all .wsz skins.
        Rectangle {
          visible: root.repeatMode === "track"
          anchors.right: parent.right
          anchors.top: parent.top
          width: Math.max(9, Math.round(7 * root.unit))
          height: Math.max(10, Math.round(8 * root.unit))
          color: "#000000"
          border.width: 1
          border.color: root.ledInk
          Text {
            anchors.centerIn: parent
            text: "1"
            color: root.ledInk
            font.family: Skin.keyFamily || Skin.family
            font.pixelSize: Math.max(7, Math.round(6 * root.unit))
            renderType: Text.NativeRendering
          }
        }
        Rectangle {
          visible: repArea.containsMouse
          anchors.fill: parent
          color: "transparent"
          border.width: Math.max(1, Math.round(root.unit * 0.75))
          border.color: Skin.worn.accent || "#ffffff"
          opacity: 0.85
        }
      }
    }
  }

  Component {
    id: strip
    Item {
      WinampArt { art: "w-shade"; unit: root.unit }
      WinampBars { x: 79 * root.unit; y: 5 * root.unit; unit: root.unit; strip: true; playing: root.dancing; visible: root.playing || root.hasTrack }
      WinampWord {
        visible: root.hasTrack || root.playing
        x: 144 * root.unit - width
        y: 7 * root.unit - height / 2
        unit: root.unit
        text: root.mins
        color: Skin.worn.mqInk || Skin.worn.ink
      }
      WinampWord {
        visible: root.hasTrack || root.playing
        x: 147 * root.unit
        y: 7 * root.unit - height / 2
        unit: root.unit
        text: (root.secs < 10 ? "0" : "") + root.secs
        color: Skin.worn.mqInk || Skin.worn.ink
      }
      Repeater {
        model: [["prev", 167, 10, "Previous"], ["play", 177, 9, "Play"], ["pause", 187, 9, "Pause"], ["stop", 197, 9, "Stop"],
          ["next", 206, 9, "Next"], ["eject", 215, 10, "Search"], ["min", 244, 9, "Put away"], ["shade", 254, 9, "Open up"], ["close", 264, 9, "Close"]]
        MouseArea {
          required property var modelData
          readonly property string cursorRole: ({ min: "wsmin", shade: "wswinbut", close: "wsclose" })[modelData[0]] || ""
          x: modelData[1] * root.unit
          y: 2 * root.unit
          width: modelData[2] * root.unit
          height: 10 * root.unit
          cursorShape: Qt.PointingHandCursor
          Accessible.role: Accessible.Button
          Accessible.name: modelData[3]
          onClicked: root.press(modelData[0])
        }
      }
      WinampArt { art: "w-shade-pos"; unit: root.unit; x: 226 * root.unit; y: 4 * root.unit }
      WinampArt {
        visible: root.hasTrack || root.playing
        art: "w-shade-knob"
        unit: root.unit
        x: Math.round(226 + root.shownProgress * 14) * root.unit
        y: 4 * root.unit
      }
      MouseArea {
        readonly property string cursorRole: "wsposbar"
        x: 226 * root.unit
        y: 3 * root.unit
        width: 17 * root.unit
        height: 9 * root.unit
        cursorShape: Qt.PointingHandCursor
        function calc(mx) { return Math.max(0, Math.min(1, (mx - 1.5 * root.unit) / (14 * root.unit))) }
        onPressed: function(e) { root.seekAt = calc(e.x); root.seeking = true }
        onPositionChanged: function(e) { if (pressed) root.seekAt = calc(e.x) }
        onReleased: function(e) { root.seekAt = calc(e.x); root.seekMoved(root.seekAt); root.seeking = false }
        onCanceled: root.seeking = false
      }
    }
  }

  WheelHandler {
    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    blocking: true
    onWheel: function(event) {
      var dy = event.pixelDelta.y || event.angleDelta.y
      if (dy !== 0) root.wheelTurned(dy > 0 ? 1 : -1)
    }
  }

  function press(key) {
    if (key === "prev") prevClicked()
    else if (key === "play") playClicked()
    else if (key === "pause") pauseClicked()
    else if (key === "stop") stopClicked()
    else if (key === "next") nextClicked()
    else if (key === "eject") ejectClicked()
    else if (key === "shade") shadeClicked()
    else closeClicked()
  }
}
