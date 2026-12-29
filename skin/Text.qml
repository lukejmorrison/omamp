import QtQuick as Quick

Quick.Text {
  id: root
  // A one-pixel drop shadow to the right and below, only drawn by a skin. Smooth
  // letters get one hard copy; three would thicken them.
  property string skinShadow: ""
  property int skinShadowSize: 1

  renderType: Skin.on ? Quick.Text.NativeRendering : Skin.plainRenderType

  Quick.Loader {
    active: Skin.on && root.skinShadow !== "" && root.text !== ""
    z: -1
    sourceComponent: Quick.Item {
      Quick.Repeater {
        model: Skin.smooth ? [[1, 1]] : [[1, 0], [0, 1], [1, 1]]
        Quick.Text {
          required property var modelData
          x: modelData[0] * root.skinShadowSize * Skin.u
          y: modelData[1] * root.skinShadowSize * Skin.u
          width: root.width
          height: root.height
          text: root.text
          textFormat: root.textFormat
          font: root.font
          elide: root.elide
          horizontalAlignment: root.horizontalAlignment
          verticalAlignment: root.verticalAlignment
          color: root.skinShadow
          renderType: root.renderType
        }
      }
    }
  }
}
