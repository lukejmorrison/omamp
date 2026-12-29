import QtQuick
import "."

// A key in a .wsz window, in the skin's own metal: plain, or one that stays lit (`toggle`).
Item {
  id: root
  property real unit: 1
  property string label: ""
  property string icon: ""
  // A small arrow back in front of the label.
  property bool back: false
  property bool toggle: false
  property bool lit: false
  property bool leftAlign: false
  property string hint: ""
  property bool quietPointer: false
  readonly property bool held: area.pressed && area.containsMouse
  readonly property color ink: !enabled ? Skin.worn.offInk || Skin.worn.dim
    : toggle && lit ? Skin.worn.chosenInk : toggle ? Skin.worn.tabInk || Skin.worn.keyInk : Skin.worn.keyInk
  signal clicked()

  implicitWidth: words.implicitWidth + Skin.wpx(16)
  implicitHeight: Math.round(16 * unit * Skin.dpr) / Skin.dpr
  Accessible.role: Accessible.Button
  Accessible.name: hint || label
  Accessible.onPressAction: root.clicked()

  NineSlice {
    anchors.fill: parent
    settled: false
    unit: root.unit
    art: Skin.wornArt(root.toggle ? "toggle" + (root.held ? "down" : "") + (root.lit ? "on" : "")
      : root.held ? "keydown" : area.containsMouse && root.enabled ? "keyover" : "key")
    slice: root.toggle ? 6 : 4
  }
  Row {
    id: words
    spacing: Skin.wpx(root.label ? 7 : 0)
    x: root.leftAlign ? Skin.wpx(10) : Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    y: Math.round((root.height - height) / 2 * Skin.dpr) / Skin.dpr + (root.held && !root.toggle ? root.unit : 0)
    WinampChevron {
      visible: root.back
      unit: root.unit
      color: root.ink
      anchors.verticalCenter: parent.verticalCenter
    }
    Text {
      visible: root.icon !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: root.icon
      color: root.ink
      font.family: Skin.family
      font.pixelSize: Skin.wfont(16)
      renderType: Text.NativeRendering
    }
    WinampWord {
      visible: root.label !== ""
      anchors.verticalCenter: parent.verticalCenter
      unit: root.unit
      text: root.label
      color: root.ink
    }
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
