import QtQuick
import "."

// Modular resizable Winamp 2.x Playlist Editor window frame from PLEDIT.BMP (exact Webamp spec).
// Top: 25px left + repeating 25px fill + centered 100px title + repeating 25px fill + 25px right (20px tall).
// Sides: 12px left rail + 20px right rail repeating vertically; interior filled with PLEDIT.TXT NormalBG.
Item {
  id: root
  property real unit: Skin.artUnit
  signal closeClicked()
  signal shadeClicked()

  readonly property real topH: Math.round(20 * unit)
  readonly property real leftW: Math.round(12 * unit)
  readonly property real rightW: Math.round(20 * unit)
  readonly property real botH: Math.round(10 * unit)
  readonly property real tlW: Math.round(25 * unit)
  readonly property real trW: Math.round(25 * unit)
  readonly property real titleW: Math.round(100 * unit)
  readonly property real titleX: Math.round((width - titleW) / 2)

  // Solid PLEDIT.TXT NormalBG interior (guaranteed clean contrast behind sidebar, search, playlists, settings)
  Rectangle {
    anchors.fill: parent
    color: Skin.p.panel || "#000000"
  }

  // Left vertical rail (12x29 tiled vertically at scale=unit)
  Item {
    x: 0; y: root.topH
    width: root.leftW
    height: Math.max(0, root.height - root.topH - root.botH)
    clip: true
    Image {
      width: 12
      height: Math.ceil(parent.height / root.unit)
      scale: root.unit
      transformOrigin: Item.TopLeft
      source: Skin.wszDeck ? Skin.modeArt("pl-left") : ""
      fillMode: Image.TileVertically
      smooth: false
    }
  }

  // Right vertical rail (20x29 tiled vertically at scale=unit)
  Item {
    x: root.width - root.rightW; y: root.topH
    width: root.rightW
    height: Math.max(0, root.height - root.topH - root.botH)
    clip: true
    Image {
      width: 20
      height: Math.ceil(parent.height / root.unit)
      scale: root.unit
      transformOrigin: Item.TopLeft
      source: Skin.wszDeck ? Skin.modeArt("pl-right") : ""
      fillMode: Image.TileVertically
      smooth: false
    }
  }

  // Bottom border strip (bottom 10 art px of PLEDIT bottom repeating tile at scale=unit)
  Item {
    x: 0; y: root.height - root.botH
    width: root.width
    height: root.botH
    clip: true
    Image {
      y: -Math.round(28 * root.unit)
      width: Math.ceil(parent.width / root.unit)
      height: 38
      scale: root.unit
      transformOrigin: Item.TopLeft
      source: Skin.wszDeck ? Skin.modeArt("pl-bot") : ""
      fillMode: Image.TileHorizontally
      smooth: false
    }
  }

  // Top bar (20px tall): left corner + left fill + centered 100px title + right fill + right corner
  Item {
    x: 0; y: 0
    width: root.width
    height: root.topH

    // Left repeating fill
    Item {
      x: root.tlW; y: 0
      width: Math.max(0, root.titleX - root.tlW)
      height: root.topH
      clip: true
      Image {
        width: Math.ceil(parent.width / root.unit)
        height: 20
        scale: root.unit
        transformOrigin: Item.TopLeft
        source: Skin.wszDeck ? Skin.modeArt("pl-top") : ""
        fillMode: Image.TileHorizontally
        smooth: false
      }
    }

    // Right repeating fill
    Item {
      x: root.titleX + root.titleW; y: 0
      width: Math.max(0, root.width - root.trW - (root.titleX + root.titleW))
      height: root.topH
      clip: true
      Image {
        width: Math.ceil(parent.width / root.unit)
        height: 20
        scale: root.unit
        transformOrigin: Item.TopLeft
        source: Skin.wszDeck ? Skin.modeArt("pl-top") : ""
        fillMode: Image.TileHorizontally
        smooth: false
      }
    }

    // Top-left corner (25x20)
    Image {
      x: 0; y: 0
      width: root.tlW; height: root.topH
      source: Skin.wszDeck ? Skin.modeArt("pl-tl") : ""
      smooth: false
      fillMode: Image.Stretch
    }

    // Centered 100x20 title
    Image {
      x: root.titleX; y: 0
      width: root.titleW; height: root.topH
      source: Skin.wszDeck ? Skin.modeArt("pl-title") : ""
      smooth: false
      fillMode: Image.Stretch
    }

    // Top-right corner (25x20)
    Image {
      x: root.width - root.trW; y: 0
      width: root.trW; height: root.topH
      source: Skin.wszDeck ? Skin.modeArt("pl-tr") : ""
      smooth: false
      fillMode: Image.Stretch
    }

    // Working PLEDIT Shade button (swap to Mini Player) & Close button
    MouseArea {
      x: root.width - Math.round(21 * root.unit)
      y: Math.round(3 * root.unit)
      width: Math.round(9 * root.unit)
      height: Math.round(9 * root.unit)
      cursorShape: Qt.PointingHandCursor
      onClicked: root.shadeClicked()
      Image {
        anchors.fill: parent
        visible: parent.pressed
        source: Skin.wszDeck ? Skin.modeArt("pl-shade") : ""
        smooth: false
        fillMode: Image.Stretch
      }
    }
    MouseArea {
      x: root.width - Math.round(11 * root.unit)
      y: Math.round(3 * root.unit)
      width: Math.round(9 * root.unit)
      height: Math.round(9 * root.unit)
      cursorShape: Qt.PointingHandCursor
      onClicked: root.closeClicked()
      Image {
        anchors.fill: parent
        visible: parent.pressed
        source: Skin.wszDeck ? Skin.modeArt("pl-close") : ""
        smooth: false
        fillMode: Image.Stretch
      }
    }
  }
}
