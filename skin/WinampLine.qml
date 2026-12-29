import QtQuick
import "."

// One line of plain words in a .wsz window.
Text {
  property int size: 13
  color: Skin.worn.ink
  font.family: Skin.family
  font.pixelSize: Skin.wfont(size)
  renderType: Text.NativeRendering
  textFormat: Text.PlainText
  verticalAlignment: Text.AlignVCenter
  elide: Text.ElideRight
  maximumLineCount: 1
}
