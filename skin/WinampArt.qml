import QtQuick
import "."

// One picture of a .wsz skin, `unit` to a picture pixel, never smoothed.
Image {
  id: root
  property string art: ""
  property real unit: 1
  source: Skin.wszDeck && art !== "" ? Skin.modeArt(art) : ""
  smooth: false
  width: Math.round(implicitWidth * unit * Skin.dpr) / Skin.dpr
  height: Math.round(implicitHeight * unit * Skin.dpr) / Skin.dpr
}
