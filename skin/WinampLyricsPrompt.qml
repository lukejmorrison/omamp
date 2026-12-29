import QtQuick
import "."
import ".."

// Asks once whether to put in the lyrics plugin.
Item {
  id: root
  property var model: null
  property real unit: 1
  readonly property alias card: box
  visible: !!model && model.lyricsPrompt
  MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.model.dropLyrics(); onWheel: function(wheel) { wheel.accepted = true } }
  Item {
    id: box
    readonly property string cursorRole: "normal"
    width: Math.min(root.width - Skin.wpx(16), Skin.wpx(380))
    height: prompt.item ? prompt.item.implicitHeight + Skin.wpx(32) : 0
    x: Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    y: Math.round((root.height - height) / 2 * Skin.dpr) / Skin.dpr
    MouseArea { anchors.fill: parent }
    Rectangle { anchors.fill: parent; anchors.margins: 3 * root.unit; color: Skin.worn.list }
    NineSlice { anchors.fill: parent; settled: false; unit: root.unit; art: Skin.wornArt("menu"); slice: 6 }
    Loader {
      id: prompt
      active: root.visible
      x: Skin.wpx(16)
      y: Skin.wpx(16)
      width: parent.width - 2 * x
      sourceComponent: LyricsInstallPrompt {
        service: root.model.service
        surfaceKey: root.model.panel.lyricsRequestKey
        onCanceled: root.model.dropLyrics()
      }
    }
  }
}
