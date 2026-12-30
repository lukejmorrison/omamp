import QtQuick
import "."
import ".."

// NOW PLAYING: the cover, what it is, what comes next, and four keys that stay lit.
WinampFrame {
  id: root
  property var model: null
  readonly property var service: model ? model.player : null
  readonly property bool wide: width >= 250 * unit
  readonly property bool small: unit < 1.7
  readonly property bool labels: wide && !small
  readonly property bool pictures: !!service && service.artworkEnabled
  shaded: Skin.winampShadeArt
  title: !Skin.pack || !Skin.pack.titles ? "" : wide ? "title-now" : "title-cover"
  plate: Skin.pack && Skin.pack.titles ? "" : wide ? "NOW PLAYING" : "COVER"
  strip: model && model.title ? model.song : "NOTHING PLAYING"

  Item {
    visible: !root.shaded
    x: root.rail
    y: root.head
    width: root.width - 2 * root.rail
    height: root.height - root.head - root.foot
    id: inside

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.RightButton
      onPressed: function(mouse) {
        if (!root.model) return
        var at = mapToItem(null, mouse.x, mouse.y)
        root.model.openNowPlayingMenu(at.x, at.y)
      }
    }

    Item {
      id: cover
      readonly property real side: Math.floor((root.wide ? parent.height : Math.min(parent.height - Skin.wpx(24), parent.width - Skin.wpx(52))) * Skin.dpr) / Skin.dpr
      visible: root.pictures
      width: root.pictures ? side : 0
      height: side
      Rectangle { anchors.fill: parent; color: Skin.worn.mat || Skin.worn.list }
      RetryImage {
        id: picture
        anchors.fill: parent
        requestedSource: root.model ? root.model.art : ""
        sourceSize.width: Math.ceil(cover.side * Skin.dpr)
        sourceSize.height: Math.ceil(cover.side * Skin.dpr)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: status === Image.Ready
      }
      WinampLine {
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: "\uDB80\uDF88"
        size: 28
        color: Skin.worn.dim
      }
      MouseArea {
        anchors.fill: parent
        enabled: !!root.service && root.service.currentAlbumContextAvailable
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        Accessible.name: "Open this album"
        onClicked: root.service.currentContext("album", function(thing) { root.model.openItem(thing) })
      }
    }
    WinampLine {
      visible: !root.wide
      y: cover.height + Skin.wpx(4)
      width: cover.width
      height: Skin.wpx(20)
      size: 12
      color: Skin.worn.dim
      text: root.model ? root.model.title || "Nothing playing" : ""
    }

    Item {
      id: words
      visible: root.wide
      x: cover.width + Skin.wpx(root.pictures ? 8 : 4)
      width: bank.x - x - Skin.wpx(8)
      height: parent.height
      clip: true
      Column {
        id: about
        width: parent.width
        Text {
          id: name
          width: parent.width
          text: root.model ? root.model.title || "Nothing playing" : ""
          color: Skin.worn.accent
          font.family: Skin.family
          font.bold: true
          font.pixelSize: Skin.wfont(root.small ? 15 : 22)
          lineHeightMode: Text.FixedHeight
          lineHeight: Skin.wpx(root.small ? 20 : 28)
          renderType: Text.NativeRendering
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: root.small ? 1 : 2
          elide: Text.ElideRight
        }
        WinampLine {
          width: parent.width
          height: Skin.wpx(root.small ? 16 : 20)
          size: root.small ? 12 : 14
          text: root.model ? root.model.by || (root.model.title ? "" : "Choose something to play") : ""
          MouseArea {
            width: Math.min(parent.width, parent.implicitWidth)
            height: parent.height
            enabled: !!root.service && root.service.currentArtistContextAvailable
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.service.currentContext("artist", function(thing) { root.model.openItem(thing) })
          }
        }
        WinampLine {
          width: parent.width
          height: Skin.wpx(20)
          visible: !root.small && text !== ""
          size: 12
          color: Skin.worn.dim
          text: root.model ? root.model.album : ""
        }
        // Your stars for the song, and how often you played it; where there is room for them.
        Row {
          id: rating
          readonly property var song: root.service ? root.service.currentTrackItem : null
          readonly property string id: WinampHistory.idOf(song)
          readonly property int stars: WinampHistory.stars(id)
          readonly property int plays: WinampHistory.plays(id)
          property int over: 0
          height: Skin.wpx(root.small ? 16 : 20)
          visible: id !== "" && words.height - below.height - name.height - Skin.wpx(root.small ? 16 : 40) >= height
          Repeater {
            model: 5
            WinampLine {
              id: star
              required property int index
              readonly property bool on: index < (rating.over || rating.stars)
              width: Skin.wpx(root.small ? 14 : 17)
              height: rating.height
              size: root.small ? 12 : 15
              elide: Text.ElideNone
              color: on ? Skin.worn.gold || Skin.worn.accent : Skin.worn.dim
              text: on ? "\uDB81\uDCCE" : "\uDB81\uDCD2"
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: star.index ? star.index + 1 + " stars" : "1 star"
                onContainsMouseChanged: rating.over = containsMouse ? star.index + 1 : rating.over === star.index + 1 ? 0 : rating.over
                // The star that is the last one lit takes them all away again.
                onClicked: { WinampHistory.rate(rating.song, rating.stars === star.index + 1 ? 0 : star.index + 1); rating.over = 0 }
              }
            }
          }
          WinampLine {
            leftPadding: Skin.wpx(6)
            width: Math.max(0, words.width - x)
            height: rating.height
            size: 12
            color: Skin.worn.dim
            text: rating.plays ? rating.plays + (rating.plays === 1 ? " play" : " plays") : ""
          }
        }
      }
      Column {
        id: below
        width: parent.width
        anchors.bottom: parent.bottom
        readonly property real row: Skin.wpx(root.small ? 16 : 20)
        WinampLine { visible: !!root.model && !!root.model.upNext; width: parent.width; height: parent.row; size: 12; color: Skin.worn.dim; text: "Up next" }
        WinampLine { visible: !!root.model && !!root.model.upNext; width: parent.width; height: parent.row; text: root.model && root.model.upNext ? root.model.upNext.name : "" }
        WinampLine {
          width: parent.width
          height: parent.row
          size: 12
          color: Skin.worn.dim
          text: !root.service ? "" : WinampEngine.sleepActive ? WinampEngine.sleepText()
            : root.service.hasMedia ? root.service.playbackDeviceName : ""
        }
      }
    }

    // Whether a song is liked is asked again when the player opens: not a reason to blink.
    Timer {
      id: asking
      readonly property bool asked: !!root.service && root.service.currentTrackSaveChecking === true
      interval: 1200
      onAskedChanged: if (asked) restart(); else stop()
      Component.onCompleted: if (asked) start()
    }
    Column {
      id: bank
      width: Skin.wpx(root.labels ? 112 : 44)
      x: parent.width - width
      spacing: Skin.wpx(4)
      readonly property real each: Math.floor((inside.height - 3 * spacing) / 4 * Skin.dpr) / Skin.dpr
      Repeater {
        model: [["like", "LIKE", "Like"], ["lyrics", "LYRICS", "Lyrics and visualizer"], ["device", "DEVICE", "Where it plays"], ["sleep", "SLEEP", "Sleep timer"]]
        WinampKey {
          id: key
          required property var modelData
          readonly property string what: modelData[0]
          width: bank.width
          height: bank.each
          unit: root.unit
          toggle: true
          leftAlign: root.labels
          label: root.labels ? modelData[1] : ""
          hint: modelData[2]
          lit: !root.service ? false : what === "like" ? root.service.currentTrackSaved : what === "sleep" ? WinampEngine.sleepActive : what === "lyrics" ? Skin.winampShowStage : false
          enabled: !!root.service && (what === "like" ? root.service.currentTrackSaveAvailable || asking.running : true)
          visible: what !== "lyrics" || !!root.service && root.service.showLyrics
          icon: what === "like" ? (lit ? "\uDB80\uDED1" : "\uDB80\uDED5") : what === "lyrics" ? "\uDB82\uDC03" : what === "device" ? "\uDB81\uDCC3" : "\uDB81\uDD94"
          onClicked: {
            if (what === "like") root.service.toggleCurrentTrackSaved()
            else if (what === "lyrics") root.model.lyrics()
            else if (what === "device") root.model.deviceMenu(key)
            else root.model.sleepMenu(key)
          }
        }
      }
    }
  }
}
