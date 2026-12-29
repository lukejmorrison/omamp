import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

Ui.BorderSurface {
  id: root
  // A frame name from the skin ("library", "list", "now", "menu", "notice",
  // "ok", "warn", "bad", "keycap"), "art" (a cover's mat) or "" for the plain
  // surface.
  property string skin: ""
  // A head bar inside the frame. `skinRise` lifts the frame over what sits right
  // above it, so a row of controls can stand in the bar.
  property real skinBar: 0
  property real skinRise: 0
  property string skinTitle: ""
  // Off where a cover has no room round it for its card.
  property bool skinCard: true
  readonly property bool skinned: Skin.on && skin !== ""
  // A disc has a rim of its own, and no card or corners.
  property bool square: skin === "art" && !Skin.discs

  // These stay outside the loaded face so each one gives the kit's own value
  // back when the skin turns off. The border is null, not Border.none(): Qt does
  // not put a property back after a binding has given it an object.
  Binding { target: root; property: "color"; value: "transparent"; when: root.skinned }
  Binding { target: root; property: "borderSpec"; value: null; when: root.skinned }

  Loader {
    anchors.fill: parent
    z: 1
    active: root.skinned && root.square && Skin.has("cover")
    sourceComponent: NineSlice { art: Skin.mode + "-cover"; slice: Skin.slice("cover", 10) }
  }
  // A cover with no room for a card gets its line on the picture's own edge.
  Loader {
    anchors.fill: parent
    z: 1
    active: root.skinned && root.square && !root.skinCard && Skin.edged && !Skin.has("cover")
    sourceComponent: Rectangle { color: "transparent"; border.width: Skin.u; border.color: Skin.p.line }
  }
  Loader {
    anchors.fill: parent
    z: -1
    active: root.skinned
    sourceComponent: Item {
      Frame {
        anchors.fill: parent
        anchors.topMargin: -root.skinRise
        visible: root.skin !== "art"
        name: root.skin === "art" ? "menu" : root.skin
        bar: root.skinBar
        title: root.skinTitle
      }
      Rectangle {
        anchors.fill: parent
        anchors.margins: -2 * Skin.u
        anchors.topMargin: Skin.u
        anchors.leftMargin: Skin.u
        anchors.rightMargin: -5 * Skin.u
        anchors.bottomMargin: -5 * Skin.u
        visible: root.square && Skin.smooth && !!Skin.p.cel
        color: Skin.smooth && Skin.p.cel || "transparent"
      }
      Rectangle {
        anchors.fill: parent
        anchors.margins: (Skin.has("cover") ? -3 : -2) * Skin.u
        visible: root.square && Skin.pack.coverCard !== false && (root.skinCard || !Skin.has("cover") && !Skin.edged)
        color: Skin.p.line
        // A round-cornered cover sits on a round-cornered card.
        radius: Skin.has("cover") ? 7 * Skin.u : 0
        Rectangle { anchors.fill: parent; anchors.margins: Skin.u; color: Skin.has("cover") ? Skin.p.list : Skin.p.mat; radius: Math.max(0, parent.radius - Skin.u) }
      }
    }
  }
}
