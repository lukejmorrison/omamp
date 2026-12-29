import QtQuick
import "."

// A picture in the middle of a frame's top edge that keeps its size while the edge
// stretches, for a skin whose title bar carries a word: `crest: { art, y }` on a
// frame or on the tray.
Image {
  id: root
  property var spec: null
  Settle { id: even; of: root; carried: true }
  transform: Translate { x: even.dx; y: even.dy }
  visible: !!spec && implicitWidth > 0
  source: spec ? Skin.modeArt(spec.art) : ""
  smooth: Skin.soft
  width: implicitWidth * Skin.artUnit
  height: implicitHeight * Skin.artUnit
  x: parent ? Math.round((parent.width - width) / 2 / Skin.u) * Skin.u : 0
  y: spec ? (spec.y || 0) * Skin.u : 0
}
