import QtQuick
import "."

// A pixel skin's picture at its own size, on whole screen pixels (Settle).
Image {
  id: root
  smooth: false
  width: implicitWidth * Skin.artUnit
  height: implicitHeight * Skin.artUnit
  transform: Translate { x: even.dx; y: even.dy }
  Settle { id: even; of: root; carried: true }
}
