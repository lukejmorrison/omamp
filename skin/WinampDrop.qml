import QtQuick
import "."

// A window that takes a .wsz file dropped on it and puts the skin on.
DropArea {
  id: root
  property real unit: 1
  property string refused: ""
  readonly property bool lit: containsDrag
  // Qt asks the desktop's file portal first and gives no addresses when that fails, though
  // the plain list came along with the drag.
  function filesOf(drag) {
    if (drag.urls && drag.urls.length) return drag.urls
    if (drag.formats.indexOf("text/uri-list") < 0) return []
    return String(drag.getDataAsString("text/uri-list")).split(/[\r\n]+/).filter(function(line) { return line !== "" && line[0] !== "#" })
  }
  function skinIn(urls) {
    for (var i = 0; i < urls.length; i++)
      if (/\.(wsz|zip)$/i.test(String(urls[i]).split(/[?#]/)[0])) return String(urls[i])
    return ""
  }
  onEntered: function(drag) {
    refused = skinIn(filesOf(drag)) === "" ? "ONLY .WSZ SKINS FIT HERE" : ""
    drag.accept(Qt.CopyAction)
  }
  onDropped: function(drop) {
    var file = skinIn(filesOf(drop))
    drop.accept(Qt.CopyAction)
    if (file) Skin.importWsz(file)
    else Skin.wszReport(false, "", "Only .wsz skins fit here.")
  }
  Rectangle {
    anchors.fill: parent
    visible: root.lit
    color: Skin.worn.mqBg || "#000000"
    opacity: 0.86
  }
  Rectangle {
    anchors.fill: parent
    visible: root.lit
    color: "transparent"
    border.width: Math.round(2 * root.unit)
    border.color: Skin.worn.mqInk || Skin.worn.ink
    WinampWord {
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 8 * root.unit)
      elide: Text.ElideRight
      unit: root.unit
      text: root.refused || "DROP .WSZ SKIN TO APPLY"
      color: Skin.worn.mqInk || Skin.worn.ink
    }
  }
}
