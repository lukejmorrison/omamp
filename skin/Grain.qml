import QtQuick
import "."

// The metal's own grain: one small picture repeated over a skin's housing, for a skin
// that asks (`frames.tray.grain: { art, top, side, foot }`, in units from the edges).
Item {
  id: root
  property var spec: null
  anchors.fill: parent
  anchors.topMargin: Skin.px(spec && spec.top || 0)
  anchors.leftMargin: Skin.px(spec && spec.side || 0)
  anchors.rightMargin: Skin.px(spec && spec.side || 0)
  anchors.bottomMargin: Skin.px(spec && spec.foot || 0)
  Image {
    width: root.width / Skin.artUnit
    height: root.height / Skin.artUnit
    scale: Skin.artUnit
    transformOrigin: Item.TopLeft
    source: root.spec ? Skin.modeArt(root.spec.art) : ""
    fillMode: Image.Tile
    horizontalAlignment: Image.AlignLeft
    verticalAlignment: Image.AlignTop
    smooth: Skin.soft
  }
}
