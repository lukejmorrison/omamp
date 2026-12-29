import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "."

Ui.TextField {
  id: root
  property bool skinSearch: false
  // These stay outside the loaded face so each one gives the kit's own value
  // back when the skin turns off.
  // The font is always bound: Qt does not put the parts of a font back.
  Binding { target: root; property: "font.family"; value: Skin.on ? Skin.family : Commons.Style.font.family }
  Binding { target: root; property: "font.pixelSize"; value: Skin.on ? Style.textSize : Commons.Style.font.body }
  Binding { target: root; property: "renderType"; value: TextInput.NativeRendering; when: Skin.on }
  Binding { target: root; property: "color"; value: Skin.p.listInk; when: Skin.on }
  Binding { target: root; property: "placeholderTextColor"; value: Skin.p.listDim; when: Skin.on }
  Binding { target: root; property: "leftPadding"; value: (root.skinSearch ? 30 : 10) * Skin.u; when: Skin.on }
  Binding { target: root; property: "topPadding"; value: 5 * Skin.u; when: Skin.on }
  Binding { target: root; property: "bottomPadding"; value: 5 * Skin.u; when: Skin.on }
  Binding { target: root.background; property: "opacity"; value: 0; when: Skin.on }

  Loader {
    anchors.fill: parent
    z: -1
    active: Skin.on
    sourceComponent: Item {
      NineSlice { anchors.fill: parent; art: Skin.mode + "-field"; slice: Skin.slice("field", 6) }
      Rectangle {
        anchors.fill: parent
        anchors.margins: -Skin.u
        color: "transparent"
        radius: Skin.corner(height / 2)
        border.width: 2 * Skin.u
        border.color: Skin.p.focus
        visible: root.hasCursor
      }
      Text {
        visible: root.skinSearch
        x: 10 * Skin.u
        y: Math.round((root.height / Skin.u - 16) / 2) * Skin.u
        text: "\ue90b"
        color: Skin.p.listDim
        font.family: Skin.family
        font.pixelSize: Style.iconSize
      }
    }
  }
}
