import QtQuick
import "."

// SET: the skins as they look, a key to bring in more, how the windows open, and the
// same Spotify settings the plain player has.
Item {
  id: root
  property var model: null
  property real unit: 1
  readonly property var panel: model ? model.panel : null
  readonly property var service: model ? model.service : null
  readonly property alias flick: page
  Component.onCompleted: WinampLibrary.checkTools()
  readonly property bool typing: deviceName.input.activeFocus || idle.input.activeFocus
  readonly property real gap: Skin.wpx(8)
  readonly property var winamps: Skin.availableSkins.filter(function(skin) { return skin.wszDeck === true })

  component Head: WinampLine { width: parent.width; height: Skin.wpx(30); size: 14; font.bold: true; color: Skin.worn.gold || Skin.worn.accent }
  component Setting: Item {
    id: setting
    property string name: ""
    property string more: ""
    default property alias keys: right.data
    width: parent.width
    height: Math.max(Skin.wpx(40), right.height + Skin.wpx(8))
    Column {
      width: parent.width - right.width - root.gap
      anchors.verticalCenter: parent.verticalCenter
      WinampLine { width: parent.width; height: Skin.wpx(18); text: setting.name }
      WinampLine { width: parent.width; height: Skin.wpx(16); visible: text !== ""; size: 12; color: Skin.worn.dim; text: setting.more }
    }
    Row { id: right; spacing: root.px(1); x: parent.width - width; anchors.verticalCenter: parent.verticalCenter }
  }
  component Switch: Setting {
    id: change
    property bool on: false
    signal flipped()
    WinampKey { width: Skin.wpx(56); unit: root.unit; toggle: true; lit: change.on; label: change.on ? "ON" : "OFF"; hint: change.name; onClicked: change.flipped() }
  }
  function px(n) { return Math.round(n * unit * Skin.dpr) / Skin.dpr }

  Flickable {
    id: page
    anchors.fill: parent
    clip: true
    interactive: false
    contentHeight: column.height + Skin.wpx(12)
    onContentHeightChanged: contentY = Math.max(0, Math.min(contentY, contentHeight - height))
    WinampScroll { list: page }
    Column {
      id: column
      x: root.gap
      width: page.width - 2 * root.gap

      Head { text: "Winamp skins" }
      Item {
        width: parent.width
        height: Skin.wpx(40)
        WinampKey { id: bring; y: Skin.wpx(6); height: Skin.wpx(28); unit: root.unit; label: Skin.wszImporting ? "READING..." : "IMPORT .WSZ..."; enabled: !Skin.wszImporting && !Skin.wszPicking; onClicked: Skin.pickWsz() }
        WinampLine { x: bring.width + root.gap; width: parent.width - x; height: parent.height; size: 12; color: Skin.wszNote && !Skin.wszNoteOk ? Skin.worn.bad : Skin.worn.dim; text: Skin.wszNote || "Drop any .wsz skin here (browse 90,000+ at skins.webamp.org)." }
      }
      Grid {
        id: grid
        columns: Math.max(2, Math.min(4, Math.floor(column.width / Skin.wpx(200))))
        spacing: root.gap
        Repeater {
          model: root.winamps
          Item {
            id: card
            required property var modelData
            readonly property bool on: Skin.effectiveSkin === modelData.slug
            width: Math.floor((column.width - root.gap * (grid.columns - 1)) / grid.columns * Skin.dpr) / Skin.dpr
            height: well.height + Skin.wpx(20)
            Item {
              id: well
              width: parent.width
              height: Math.round((picture.height + Skin.wpx(8)) * Skin.dpr) / Skin.dpr
              NineSlice { anchors.fill: parent; settled: false; unit: root.unit; art: Skin.wornArt("list"); slice: 2 }
              Image {
                id: picture
                x: Skin.wpx(4)
                y: Skin.wpx(4)
                width: parent.width - 2 * x
                height: Math.round(width * 116 / 275 * Skin.dpr) / Skin.dpr
                source: card.modelData.preview || ""
                smooth: true
                mipmap: true
                asynchronous: true
              }
              Rectangle { anchors.fill: parent; color: "transparent"; visible: card.on || pick.containsMouse; border.width: root.unit; border.color: card.on ? Skin.worn.accent : Skin.worn.dim }
            }
            WinampLine { y: well.height; width: parent.width; height: Skin.wpx(20); text: card.modelData.name; color: card.on || pick.containsMouse ? Skin.worn.accent : Skin.worn.ink }
            MouseArea {
              id: pick
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              Accessible.role: Accessible.Button
              Accessible.name: card.modelData.name
              onClicked: Skin.selectSkin(card.modelData.slug)
            }
          }
        }
      }
      Head { text: "Windows"; height: Skin.wpx(36) }
      Setting {
        name: "Layout"
        more: Skin.winampMode === "tiled" ? "All in one window that tiles" : "Separate windows that snap together"
        WinampKey { unit: root.unit; toggle: true; lit: Skin.winampMode !== "tiled"; label: "FLOATING"; onClicked: Skin.setWinamp({ winampMode: "floating" }) }
        WinampKey { unit: root.unit; toggle: true; lit: Skin.winampMode === "tiled"; label: "TILED"; onClicked: Skin.setWinamp({ winampMode: "tiled" }) }
      }
      Setting {
        name: "Deck size"
        more: Skin.winampScale === "auto" ? "The larger one that fits this screen" : ""
        WinampKey { unit: root.unit; toggle: true; lit: Skin.winampScale === "auto"; label: "AUTO"; onClicked: Skin.setWinamp({ winampScale: "auto" }) }
        WinampKey { unit: root.unit; toggle: true; lit: Skin.winampScale === "normal"; label: "NORMAL"; onClicked: Skin.setWinamp({ winampScale: "normal" }) }
        WinampKey { unit: root.unit; toggle: true; lit: Skin.winampScale === "double"; label: "DOUBLE"; onClicked: Skin.setWinamp({ winampScale: "double" }) }
      }
      Setting {
        visible: Skin.winampMode !== "tiled"
        name: "Window places"
        more: "Stack them in the middle again"
        WinampKey { unit: root.unit; label: "RESET"; onClicked: Skin.setWinamp({ winampPlaces: null, winampShowArt: true, winampShowPl: true, winampShadeMain: false, winampShadeArt: false, winampShadePl: false, winampShadeEq: false, winampShadeStage: false }) }
      }
      Switch { name: "Equalizer"; more: "Active on Local & YouTube (visual-only on Spotify)"; on: Skin.winampShowEq; onFlipped: Skin.setWinamp({ winampShowEq: !on }) }
      Switch { name: "Lyrics & Visualizer"; more: "The words as they are sung, or a picture of the sound"; on: Skin.winampShowStage; onFlipped: Skin.setWinamp({ winampShowStage: !on, winampShadeStage: false }) }
      Switch { name: "Now Playing"; more: "The cover and what comes next"; on: Skin.winampShowArt; onFlipped: Skin.setWinamp({ winampShowArt: !on }) }
      Switch { name: "Playlist"; more: "This window. PL on the player brings it back"; on: Skin.winampShowPl; onFlipped: Skin.setWinamp({ winampShowPl: !on }) }
      Switch { name: "Custom cursors"; more: Object.keys(Skin.cursors).length ? "Use the skin's own mouse pointers" : "This skin has no mouse pointers of its own"; on: Skin.winampCustomCursors; onFlipped: Skin.setWinamp({ winampCustomCursors: !on }) }
      Switch { name: "Mini player first"; more: "From the icon in the bar"; on: root.panel.draftShowMiniPlayer; onFlipped: { root.panel.draftShowMiniPlayer = !on; root.panel.persistDraftSettings() } }
      Switch { name: "Covers"; more: "Off shows names only"; on: root.panel.draftShowArtwork; onFlipped: { root.panel.draftShowArtwork = !on; root.panel.persistDraftSettings() } }
      Switch { name: "Calm"; more: "No moving title or spectrum"; on: Skin.calm; onFlipped: Skin.setCalm(!Skin.calm) }

      Head { text: "Sources"; height: Skin.wpx(36) }
      Setting {
        name: "Local Music"
        more: WinampLibrary.scanning || WinampLibrary.scanNote ? WinampLibrary.scanNote || "Looking for music…" : WinampLibrary.count + (WinampLibrary.count === 1 ? " song" : " songs") + (WinampLibrary.folders.length ? "" : ". Add the folder your music is in")
        WinampKey { unit: root.unit; label: "ADD FOLDER"; enabled: !WinampLibrary.picking && !WinampLibrary.scanning; onClicked: WinampLibrary.pick("folder", "", function(paths, error) { if (error) WinampEngine.problem(error); else if (paths.length) WinampLibrary.addFolder(paths[0]) }) }
        WinampKey { unit: root.unit; label: "RESCAN"; enabled: !WinampLibrary.scanning && WinampLibrary.folders.length > 0; onClicked: WinampLibrary.rescan() }
      }
      Repeater {
        model: WinampLibrary.folders
        Setting {
          required property var modelData
          name: modelData.path.replace(/^\/home\/[^\/]+(?=\/|$)/, "~")
          more: !modelData.there ? "Not there right now" : modelData.count + (modelData.count === 1 ? " song" : " songs")
          WinampKey { unit: root.unit; label: "REMOVE"; hint: "Stop watching this folder. The files stay"; enabled: !WinampLibrary.scanning; onClicked: WinampLibrary.removeFolder(modelData.path) }
        }
      }
      Switch {
        name: "YouTube"
        more: {
          var t = WinampLibrary.tools
          if (!t) return "Looking for yt-dlp and mpv…"
          var gone = ["mpv", "yt-dlp"].filter(function(one) { return !t[one] })
          return gone.length ? "Needs " + gone.join(" and ") + ", which " + (gone.length > 1 ? "are" : "is") + " not installed" : "yt-dlp " + t["yt-dlp"] + ", mpv " + t.mpv
        }
        on: WinampLibrary.youtube
        onFlipped: WinampLibrary.set("youtube", on ? "off" : "on")
      }
      Setting {
        visible: WinampLibrary.youtube
        name: "YouTube sound"
        more: WinampLibrary.quality === "128k" ? "The least data" : WinampLibrary.quality === "opus" ? "Opus where there is one" : "The best there is"
        Repeater {
          model: [["best", "BEST"], ["opus", "OPUS"], ["128k", "128K"]]
          WinampKey { required property var modelData; unit: root.unit; toggle: true; lit: WinampLibrary.quality === modelData[0]; label: modelData[1]; onClicked: WinampLibrary.set("quality", modelData[0]) }
        }
      }

      Head { text: "Spotify"; height: Skin.wpx(36) }
      Setting {
        name: root.panel.connectionHeadline()
        more: root.panel.playbackStatusText()
        WinampKey {
          visible: !!root.service && (root.service.loginBusy || !root.panel.fullyConnected)
          unit: root.unit
          label: root.service && root.service.loginBusy ? "CANCEL" : "SET UP"
          onClicked: root.service.loginBusy ? root.service.cancelLogin() : root.service.login()
        }
        WinampKey { visible: root.panel.accountConnected && !root.service.loginBusy; unit: root.unit; label: "RECONNECT"; onClicked: root.service.reconnectAccount() }
        WinampKey { visible: root.panel.accountConnected && !root.service.loginBusy; unit: root.unit; label: "LOG OUT"; onClicked: root.service.logout() }
      }
      Setting {
        id: devices
        visible: root.panel.accountConnected
        name: "Playing on"
        more: root.service && root.service.playbackDeviceName ? root.service.playbackDeviceName : "No device picked"
        WinampKey { id: choose; unit: root.unit; label: "CHANGE"; onClicked: root.model.deviceMenu(choose) }
      }
      Setting {
        name: "Name of this computer"
        more: "In Spotify's list of devices"
        WinampField { id: deviceName; width: Skin.wpx(150); height: Skin.wpx(28); unit: root.unit; hint: "Omarchy Spotify"; text: root.panel.draftDeviceName; onEdited: function(text) { root.panel.draftDeviceName = text } onAccepted: root.panel.persistDraftSettings(); input.onActiveFocusChanged: if (!input.activeFocus) root.panel.persistDraftSettings() }
      }
      Setting {
        name: "Sleep when idle, minutes"
        more: "0 never sleeps"
        WinampField { id: idle; width: Skin.wpx(56); height: Skin.wpx(28); unit: root.unit; maximumLength: 4; text: root.panel.draftIdleMinutes; onEdited: function(text) { root.panel.draftIdleMinutes = text } onAccepted: root.panel.persistDraftSettings(); input.onActiveFocusChanged: if (!input.activeFocus) root.panel.persistDraftSettings() }
      }
      Setting { name: "Sound"; more: root.panel.audioQualityLabel(); WinampKey { unit: root.unit; label: "CHANGE"; onClicked: root.panel.cycleAudioQuality() } }
      Switch { name: "Lyrics key"; more: "On NOW PLAYING. Opens Lyrics & Visualizer"; on: root.panel.draftShowLyrics; onFlipped: { root.panel.draftShowLyrics = !on; root.panel.persistDraftSettings() } }
      Setting { name: "Super + Shift + M"; more: "Opens " + root.panel.draftShortcutPlayer; WinampKey { unit: root.unit; label: "CHANGE"; onClicked: root.panel.cycleShortcutPlayer() } }

      Head { text: "Words in the bar"; height: Skin.wpx(36) }
      Switch { name: "Song title"; on: root.panel.draftShowTitle; onFlipped: { root.panel.draftShowTitle = !on; root.panel.enforceScrollAvailability(); root.panel.persistDraftSettings() } }
      Switch { name: "Artist"; on: root.panel.draftShowArtist; onFlipped: { root.panel.draftShowArtist = !on; root.panel.enforceScrollAvailability(); root.panel.persistDraftSettings() } }
      Switch { name: "While paused"; on: root.panel.draftShowPausedTrack; onFlipped: { root.panel.draftShowPausedTrack = !on; root.panel.persistDraftSettings() } }
      Switch { name: "Scroll long titles"; on: root.panel.draftScrollBarText; onFlipped: { root.panel.draftScrollBarText = !on; root.panel.enforceScrollAvailability(); root.panel.persistDraftSettings() } }
      Switch { name: "Fixed width"; on: root.panel.draftFixedBarWidth; onFlipped: { root.panel.draftFixedBarWidth = !on; root.panel.enforceScrollAvailability(); root.panel.persistDraftSettings() } }
      Setting {
        name: "Widest"
        more: root.panel.maxBarTextWidthLabel()
        WinampKey { unit: root.unit; label: "CHANGE"; onClicked: { var steps = [120, 180, 240, 320, 400, 0], now = root.panel.draftMaxBarTextWidth; root.panel.draftMaxBarTextWidth = steps[now === 0 ? 0 : (steps.findIndex(function(n) { return n === 0 || n > now }))]; root.panel.enforceScrollAvailability(); root.panel.persistDraftSettings() } }
      }
      Setting {
        name: "Scroll speed"
        more: root.panel.scrollSpeedLabel()
        WinampKey { unit: root.unit; label: "CHANGE"; onClicked: { var steps = [0.5, 1, 1.5, 2], now = root.panel.draftScrollSpeed, at = steps.findIndex(function(n) { return n > now + 0.01 }); root.panel.draftScrollSpeed = steps[Math.max(0, at)]; root.panel.persistDraftSettings() } }
      }
    }
  }
}
