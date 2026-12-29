import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.CursorSurface {
  id: root
  // These stay outside the loaded face so each one gives the kit's own value
  // back when the skin turns off. The border is null, not Border.none(): Qt does
  // not put a property back after a binding has given it an object.
  Binding { target: root; property: "color"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "borderSpec"; value: null; when: Skin.on }

  Loader {
    anchors.fill: parent
    active: Skin.on
    sourceComponent: Item {
      Rectangle {
        anchors.fill: parent
        anchors.margins: -2 * Skin.u
        visible: Skin.keys && root.hasCursor
        color: "transparent"
        radius: Skin.radius
        border.width: Skin.u
        border.color: Skin.p.focus
      }
    }
  }
}
