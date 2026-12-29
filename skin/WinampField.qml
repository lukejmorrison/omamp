import QtQuick
import "."

// A field to type in, sunk in the skin's own metal.
Item {
  id: root
  property real unit: 1
  property alias text: input.text
  property alias input: input
  property string hint: ""
  property string icon: ""
  property int maximumLength: 200
  signal edited(string text)
  signal accepted()
  implicitHeight: Math.round(16 * unit * Skin.dpr) / Skin.dpr
  function take() { input.forceActiveFocus(); input.selectAll() }

  NineSlice { anchors.fill: parent; settled: false; unit: root.unit; art: Skin.wornArt("field"); slice: 3 }
  WinampLine {
    id: sign
    visible: root.icon !== ""
    x: Skin.wpx(8)
    height: parent.height
    width: visible ? implicitWidth : 0
    text: root.icon
    size: 16
    color: Skin.worn.dim
  }
  TextInput {
    id: input
    anchors.fill: parent
    anchors.leftMargin: sign.visible ? sign.x + sign.width + Skin.wpx(8) : Skin.wpx(8)
    anchors.rightMargin: Skin.wpx(8)
    verticalAlignment: TextInput.AlignVCenter
    clip: true
    selectByMouse: true
    color: Skin.worn.accent
    selectionColor: Skin.worn.sel || Skin.worn.accent
    selectedTextColor: Skin.worn.nowInk
    font.family: Skin.family
    font.pixelSize: Skin.wfont(13)
    renderType: TextInput.NativeRendering
    maximumLength: root.maximumLength
    onTextEdited: root.edited(text)
    onAccepted: root.accepted()
    Accessible.name: root.hint
    HoverHandler { cursorShape: Qt.IBeamCursor }
  }
  WinampLine {
    visible: input.text === "" && input.preeditText === ""
    x: input.x
    width: input.width
    height: parent.height
    text: root.hint
    color: Skin.worn.dim
  }
}
