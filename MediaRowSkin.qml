import QtQuick
import qs.Commons
import "skin"

import "Api.js" as Api

// The list row as a skin draws it. `row` is the MediaRow it stands in for; the
// clicks, drag, hints and signals stay there.
Item {
  id: root
  required property var row
  readonly property var itemData: row.itemData
  readonly property real u: Skin.u
  readonly property bool narrow: width < 400 * u
  readonly property bool all: !narrow || row.actionsExpanded
  readonly property bool current: !!itemData && !!itemData.uri && itemData.uri === row.playingUri
  // 0 as usual, 1 burnt, 2 burnt the other way round: a row being beamed away.
  property int burn: 0
  readonly property color paper: burn === 1 ? "#fff3b8" : burn === 2 ? "#7a2413" : "transparent"
  readonly property color burnInk: burn === 2 ? "#fff3b8" : "#7a2413"
  readonly property alias heart: saveButton
  readonly property alias remove: removeButton
  readonly property real titleEnd: 70 * u + Math.min(title.implicitWidth, title.width)

  // Songs, albums and playlists come on discs in a skin that has them; people do not.
  readonly property bool disc: Skin.discs && !(itemData && itemData.type === "artist")

  // The song that plays can have ink of its own (`nowInk`, `nowDim`), for a skin that
  // fills its row with a strong color.
  readonly property bool lit: current && !burn && !row.lifted && Skin.tiles && !!Skin.p.nowInk

  // How large the row stands, for a move that sends it off or lets it pop up.
  property real zoom: 1
  scale: zoom

  Loader {
    anchors.fill: parent
    active: Skin.tiles
    sourceComponent: Item {
      Frame { settled: false; anchors.fill: parent; name: Skin.drawn("rowAlt") && row.index % 2 ? "rowAlt" : "row" }
      Frame { settled: false; anchors.fill: parent; name: "rowNow"; visible: root.current && !row.lifted }
      Frame {
        settled: false
        anchors.fill: parent
        name: "rowOn"
        visible: opacity > 0 && !root.lit
        opacity: row.lifted ? 1 : light.item ? light.item.light : row.hovered || row.reorderDragging ? 1 : 0
        Loader {
          id: light
          active: Skin.springy
          sourceComponent: Spring { over: row.hovered || row.reorderDragging }
        }
      }
    }
  }
  Rectangle {
    visible: row.lifted && !Skin.tiles
    x: -2 * root.u
    y: 4 * root.u
    width: parent.width + 4 * root.u
    height: parent.height + 4 * root.u
    color: row.lifted ? Skin.p.fx.drop : "transparent"
    radius: Skin.radius
  }
  Rectangle {
    visible: row.lifted && !Skin.tiles
    anchors.fill: parent
    anchors.margins: -2 * root.u
    color: row.lifted ? Skin.p.fx.aura : "transparent"
    radius: Skin.radius
  }
  Rectangle {
    anchors.fill: parent
    color: root.burn ? root.paper : Skin.tiles ? "transparent" : row.lifted ? Skin.p.list : row.hovered || row.selected
      || row.reorderDragging ? Skin.p.hover : "transparent"
    radius: Skin.radius
  }
  Rectangle {
    visible: row.selected
    anchors.fill: parent
    color: "transparent"
    radius: Skin.radius
    border.width: 2 * root.u
    border.color: Skin.p.focus
  }
  Rectangle {
    visible: !root.burn && !row.lifted && !Skin.tiles
    x: 64 * root.u
    y: parent.height + root.u
    width: parent.width - x - 4 * root.u
    height: root.u
    color: Skin.p.rule
  }
  Image {
    visible: root.current && !root.burn
    source: root.current ? Skin.modeArt("cur") : ""
    smooth: Skin.soft
    x: 8 * root.u
    y: Skin.crisp ? Math.round((root.height - height) / 2 / root.u) * root.u : 18 * root.u
    width: Skin.crisp ? implicitWidth * Skin.artUnit : 8 * root.u
    height: Skin.crisp ? implicitHeight * Skin.artUnit : 14 * root.u
  }
  Item {
    x: 20 * root.u
    y: 5 * root.u
    width: 40 * root.u
    height: width
    visible: row.artworkEnabled
    Rectangle { anchors.fill: parent; color: root.burn ? root.burnInk : Skin.p.line; visible: !root.disc && !Skin.has("cover") }
    Rectangle { anchors.fill: parent; anchors.margins: root.u; color: Skin.p.mat; visible: !root.disc && !root.burn && !Skin.has("cover") }
    RetryImage {
      id: cover
      anchors.fill: parent
      anchors.margins: 2 * root.u
      requestedSource: row.artworkEnabled && root.itemData && root.itemData.imageUrl
        ? root.itemData.imageUrl : ""
      retryLimit: 4
      sourceSize.width: 112
      sourceSize.height: 112
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      // A sort or a removal rebuilds the rows; covers must not blink.
      cache: true
      visible: status === Image.Ready && !root.burn && !root.disc
    }
    Text {
      visible: cover.status !== Image.Ready && !root.burn && !root.disc
      x: 12 * root.u
      y: 12 * root.u
      text: row.placeholderIcon
      color: Skin.p.listDim
      font.family: Skin.family
      font.pixelSize: Style.iconSize
    }
    // Rounds the picture's corners off with the tile's own color, and frames it.
    Loader {
      anchors.fill: parent
      active: Skin.has("cover") && !root.disc
      sourceComponent: NineSlice { settled: false; art: Skin.mode + "-cover"; slice: Skin.slice("cover", 10) }
    }
    Loader {
      anchors.fill: parent
      active: root.disc
      visible: !root.burn
      sourceComponent: DiscArt { picture: cover }
    }
  }
  Text {
    id: title
    x: (row.artworkEnabled ? 70 : 24) * root.u
    y: 8 * root.u
    width: Math.max(0, actions.x - x - 8 * root.u)
    text: root.itemData ? String(root.itemData.name || "Untitled") : "Untitled"
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.burn ? root.burnInk : root.lit ? Skin.p.nowInk : Skin.p.listInk
    font.family: Skin.family
    font.pixelSize: Style.textSize
    font.bold: true
  }
  MediaByline {
    x: title.x
    y: 26 * root.u
    width: title.width
    itemData: root.itemData
    foreground: root.burn ? root.burnInk : root.lit ? Skin.p.nowDim : Skin.p.listDim
    muted: foreground
    accent: root.burn ? root.burnInk : root.lit ? Skin.p.nowInk : Skin.p.listAccent
    albumColor: foreground
    fontFamily: Skin.family
    fontPixelSize: Style.font.bodySmall
    Component.onCompleted: {
      artistText.renderType = Text.NativeRendering
      albumText.renderType = Text.NativeRendering
    }
    onArtistRequested: function(item) { row.artistRequested(item) }
    onAlbumRequested: function(item) { row.albumRequested(item) }
    onContextRequested: function(item) { row.openRequested(item) }
  }

  Row {
    id: actions
    anchors.right: parent.right
    anchors.rightMargin: 3 * root.u
    y: 13 * root.u
    opacity: root.burn ? 0 : 1

    Text {
      visible: row.durationActionVisible && root.all
      y: 4 * root.u
      rightPadding: 9 * root.u
      text: Api.millisecondsToClock(root.itemData ? root.itemData.durationMs : 0)
      color: root.lit ? Skin.p.nowDim : Skin.p.listDim
      font.family: Skin.family
      font.pixelSize: Style.font.bodySmall
    }
    Button {
      id: removeButton
      visible: row.showRemove && root.all
      skinKind: "icon"
      skinOnList: true
      skinOnNow: root.lit
      iconText: "󰅖"
      tooltipText: "Remove from this playlist"
      onClicked: row.removeRequested(root.itemData)
    }
    Button {
      id: saveButton
      visible: row.saveSupported && root.all
      skinKind: "heart"
      skinOnList: true
      skinOnNow: root.lit
      skinLit: row.saved
      tooltipText: row.saved ? "Remove from library" : "Save to library"
      onClicked: row.saveRequested(root.itemData)
    }
    Button {
      visible: row.playlistActionVisible && root.all
      skinKind: "icon"
      skinOnList: true
      skinOnNow: root.lit
      iconText: "\ue909"
      tooltipText: "Add to playlist"
      onClicked: row.playlistRequested(root.itemData)
    }
    Button {
      visible: row.queueActionVisible && root.all
      skinKind: "icon"
      skinOnList: true
      skinOnNow: root.lit
      iconText: "󰐕"
      tooltipText: "Add to queue"
      onClicked: row.queueRequested(root.itemData)
    }
    Button {
      visible: row.playActionVisible
      skinKind: "icon"
      skinOnList: true
      skinOnNow: root.lit
      iconText: "󰐊"
      tooltipText: "Play"
      onClicked: row.triggerPlay()
    }
    Button {
      visible: root.narrow
      skinKind: "icon"
      skinOnList: true
      skinOnNow: root.lit
      iconText: row.actionsExpanded ? "󰅖" : "󰇙"
      tooltipText: row.actionsExpanded ? "Hide row actions" : "Show duration and actions"
      onClicked: row.actionsExpanded = !row.actionsExpanded
    }
  }
}
