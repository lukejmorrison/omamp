import QtQuick
import "."

// A window cut from pledit.bmp: two equal 12-pixel rails, the title in the middle, and
// either the playlist's own 38-pixel bottom bar (`bar`) or its last 8 rows. Rolled up
// (`shaded`) it is the 14-pixel strip pledit.bmp keeps for that.
Item {
  id: root
  property real unit: 1
  property bool bar: false
  property bool shaded: false
  property bool keys: true
  // Title art, or words on a small plate when the skin has no such title.
  property string title: ""
  property string plate: ""
  property string strip: ""
  property string stripRight: ""
  readonly property string cursorRole: shaded ? "pwsnorm" : "pnormal"
  readonly property real rail: px(12)
  readonly property real head: px(20)
  readonly property real foot: px(bar ? 38 : 8)
  signal shadeClicked()
  signal closeClicked()
  function px(n) { return Math.round(n * unit * Skin.dpr) / Skin.dpr }

  Item { readonly property string cursorRole: "ptbar"; visible: !root.shaded; width: root.width; height: root.head }
  component Tiles: Item {
    id: tiles
    property string art: ""
    property bool down: false
    property int along: 25
    clip: true
    WinampArt {
      art: tiles.art
      width: tiles.down ? implicitWidth : Math.ceil(tiles.width / root.unit)
      height: tiles.down ? Math.ceil(tiles.height / root.unit) : implicitHeight
      scale: root.unit
      transformOrigin: Item.TopLeft
      fillMode: tiles.down ? Image.TileVertically : Image.TileHorizontally
      horizontalAlignment: Image.AlignLeft
      verticalAlignment: Image.AlignTop
    }
  }
  component WindowKey: MouseArea {
    property string cursorRole: ""
    property string art: ""
    property string hint: ""
    y: root.px(3)
    width: root.px(9)
    height: root.px(9)
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: hint
    WinampArt { visible: parent.pressed && parent.containsMouse; art: parent.art; unit: root.unit }
  }

  Loader {
    anchors.fill: parent
    active: !root.shaded
    sourceComponent: Item {
      Rectangle { anchors.fill: parent; anchors.topMargin: root.px(4); color: Skin.worn.list }
      Tiles { width: parent.width; height: root.head; art: "pl-top" }
      WinampArt { art: "pl-tl"; unit: root.unit }
      WinampArt { art: !root.keys ? "pl-tl" : root.bar ? "pl-keys-bar" : "pl-keys"; mirror: !root.keys; unit: root.unit; x: parent.width - width }
      WinampArt {
        art: root.title
        unit: root.unit
        visible: art !== ""
        x: Math.round(Math.min((parent.width - width) / 2, parent.width - root.px(root.keys ? 22 : 0) - width) / root.unit) * root.unit
      }
      Rectangle {
        visible: root.title === "" && root.plate !== ""
        color: Skin.worn.mqBg || "#000000"
        width: words.implicitWidth + root.px(8)
        height: root.px(8)
        x: Math.round((parent.width - width) / 2 / root.unit) * root.unit
        y: root.px(3)
        WinampWord { id: words; x: root.px(4); y: root.px(4) - Math.round(height / 2 * Skin.dpr) / Skin.dpr; unit: root.unit; text: root.plate; color: Skin.worn.mqInk || Skin.worn.ink }
      }
      Tiles { y: root.head; width: root.rail; height: parent.height - root.head - root.foot; down: true; art: "pl-left" }
      Tiles { x: parent.width - root.rail; y: root.head; width: root.rail; height: parent.height - root.head - root.foot; down: true; art: root.bar ? "pl-right-bar" : "pl-right-sym" }
      Tiles { visible: root.bar; x: root.px(125); y: parent.height - root.foot; width: Math.max(0, parent.width - root.px(275)); height: root.foot; art: "pl-bot" }
      WinampArt { visible: root.bar; art: "pl-bl"; unit: root.unit; y: parent.height - height }
      WinampArt { visible: root.bar; art: "pl-br"; unit: root.unit; x: parent.width - width; y: parent.height - height }
      Tiles { visible: !root.bar; x: root.px(125); y: parent.height - root.foot; width: Math.max(0, parent.width - root.px(250)); height: root.foot; art: "pl-foot" }
      Item {
        visible: !root.bar
        y: parent.height - root.foot
        width: Math.min(root.px(125), Math.round(parent.width / 2 * Skin.dpr) / Skin.dpr)
        height: root.foot
        clip: true
        WinampArt { art: "pl-foot-l"; unit: root.unit }
      }
      Item {
        visible: !root.bar
        x: Math.max(parent.width - root.px(125), Math.round(parent.width / 2 * Skin.dpr) / Skin.dpr)
        y: parent.height - root.foot
        width: parent.width - x
        height: root.foot
        clip: true
        WinampArt { art: "pl-foot-r"; unit: root.unit; x: parent.width - width }
      }
    }
  }
  Loader {
    anchors.fill: parent
    active: root.shaded
    sourceComponent: Item {
      Tiles { x: root.px(25); width: parent.width - root.px(root.keys ? 75 : 50); height: root.px(14); art: "pl-shade-m" }
      WinampArt { art: "pl-shade-l"; unit: root.unit }
      WinampArt { art: root.keys ? "pl-shade-r" : "pl-shade-l"; mirror: !root.keys; unit: root.unit; x: parent.width - width }
      WinampWord {
        x: root.px(5)
        width: parent.width - root.px(root.stripRight ? 66 : 36)
        y: root.px(7) - Math.round(height / 2 * Skin.dpr) / Skin.dpr
        elide: Text.ElideRight
        unit: root.unit
        text: root.strip
        color: Skin.worn.boxInk || Skin.worn.ink
      }
      WinampWord {
        x: parent.width - root.px(32) - width
        y: root.px(7) - Math.round(height / 2 * Skin.dpr) / Skin.dpr
        unit: root.unit
        text: root.stripRight
        color: Skin.worn.boxInk || Skin.worn.ink
      }
    }
  }
  WindowKey { visible: root.keys; x: root.width - root.px(21); cursorRole: "pwinbut"; art: "pl-shade"; hint: root.shaded ? "Open up" : "Windowshade"; onClicked: root.shadeClicked() }
  WindowKey { visible: root.keys; x: root.width - root.px(11); cursorRole: "pclose"; art: "pl-close"; hint: "Close"; onClicked: root.closeClicked() }
}
