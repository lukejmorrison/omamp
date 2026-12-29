import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "."

// The kit's searchable list. A skin draws the closed field; the open list keeps
// the shell's own font, which it sizes itself.
Ui.SearchableDropdown {
  id: root
  Binding { target: root; property: "fontFamily"; value: Commons.Style.font.family; when: Skin.on }
  // The kit's trigger BorderSurface draws its own square theme borderSpec
  // independent of foreground/accent. Clear its fill and border while a skin
  // draws the field face so no square box outline sticks out past round corners.
  readonly property var stockTrigger: root.children.length > 0 && root.children[0].children
    && root.children[0].children.length > 1 ? root.children[0].children[1] : null
  Binding { target: root.stockTrigger; property: "color"; value: "transparent"; when: Skin.on && !!root.stockTrigger }
  Binding { target: root.stockTrigger; property: "borderSpec"; value: null; when: Skin.on && !!root.stockTrigger }
  Binding { target: root; property: "foreground"; value: "transparent"; when: Skin.smooth && !root.popupOpen }
  Binding { target: root; property: "accent"; value: "transparent"; when: Skin.smooth && !root.popupOpen }

  Loader {
    // Rounded up to whole art pixels, so the kit's own edge never shows past it.
    width: Math.ceil(parent.width / Skin.u - .01) * Skin.u
    height: Math.ceil(parent.height / Skin.u - .01) * Skin.u
    active: Skin.on
    sourceComponent: NineSlice {
      id: face
      art: Skin.mode + "-field"
      slice: Skin.slice("field", 6)
      Text {
        id: label
        anchors.left: parent.left
        anchors.leftMargin: 8 * Skin.u
        width: parent.width - 34 * Skin.u
        y: Math.round((parent.height / Skin.u - 16) / 2) * Skin.u
        text: root.value ? root.currentLabel() : root.placeholderText
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: Skin.p.listInk
        font.family: Skin.family
        font.pixelSize: Style.textSize
      }
      Text {
        x: parent.width - 22 * Skin.u
        y: label.y
        text: Skin.sign("chevron", "󰁅")
        color: Skin.crisp ? Skin.p.listInk : Skin.p.listDim
        font.family: Skin.family
        font.pixelSize: Style.iconSize
      }
    }
  }
}
