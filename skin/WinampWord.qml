import QtQuick
import "."

// Words in the skin's own small letters (text.bmp), 8 picture pixels to the em.
Text {
  property real unit: 1
  font.family: Skin.keyFamily || Skin.family
  font.pixelSize: Math.max(1, Math.round(8 * unit))
  font.hintingPreference: Font.PreferNoHinting
  renderType: Text.NativeRendering
  textFormat: Text.PlainText
  maximumLineCount: 1
}
