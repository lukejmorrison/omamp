import QtQuick
import "."

// A window that takes what is dropped on it: a .wsz file puts that skin on, songs, folders and
// .m3u lists play or join the list, and so do links to YouTube.
DropArea {
  id: root
  property real unit: 1
  // Without one, as on the mini player, everything plays.
  property var model: null
  // "pl" is the window with the list: songs are added there. On the others they play.
  property string place: ""
  property string sign: ""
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
      if (/\.wsz$/i.test(String(urls[i]).split(/[?#]/)[0]) || urls.length === 1 && /\.zip$/i.test(String(urls[i]).split(/[?#]/)[0])) return String(urls[i])
    return ""
  }
  function linkIn(urls, text) {
    for (var i = 0; i < urls.length; i++) if (WinampLibrary.link(urls[i])) return WinampLibrary.link(urls[i])
    return WinampLibrary.link(String(text || "").split(/[\r\n]/)[0])
  }
  onEntered: function(drag) {
    var urls = filesOf(drag)
    sign = skinIn(urls) ? "DROP .WSZ SKIN TO APPLY" : linkIn(urls, drag.text) ? WinampEngine.idle && !(model && model.ownOpen) ? "DROP TO PLAY" : "DROP TO ADD"
      : WinampLibrary.paths(urls).length ? place === "pl" ? "DROP TO ADD" : "DROP TO PLAY" : "ONLY SONGS AND .WSZ SKINS FIT HERE"
    drag.accept(Qt.CopyAction)
  }
  onDropped: function(drop) {
    var urls = filesOf(drop), file = skinIn(urls), link = linkIn(urls, drop.text), songs = WinampLibrary.paths(urls)
    drop.accept(Qt.CopyAction)
    if (file) Skin.importWsz(file)
    else if (link) WinampEngine.takeLink(link, place === "pl" && model ? model.into("idle") : "idle")
    else if (!songs.length) WinampEngine.problem("Only songs and .wsz skins fit here")
    else if (place === "pl" && model) model.bring(songs, model.into("queue"))
    else WinampEngine.take(songs, "play")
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
      text: root.sign
      color: Skin.worn.mqInk || Skin.worn.ink
    }
  }
}
