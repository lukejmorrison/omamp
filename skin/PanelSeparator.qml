import QtQuick
import qs.Ui as Ui

Ui.PanelSeparator {
  id: root
  Binding on height { when: Skin.on; value: root.visible ? 2 * Skin.u : 0 }
  Binding on implicitHeight { when: Skin.on; value: 2 * Skin.u }
  Binding on color { when: Skin.on; value: "transparent" }
  Rectangle { visible: Skin.on; width: parent.width; height: Skin.u; color: Skin.p.sepDark || "transparent" }
  Rectangle { visible: Skin.on; width: parent.width; height: Skin.u; y: Skin.u; color: Skin.p.sepLight || "transparent" }
}
