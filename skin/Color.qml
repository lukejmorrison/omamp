pragma Singleton
import QtQuick
import qs.Commons as Commons

// The shell's Color, with the skin's palette while a skin is on.
QtObject {
  id: root
  readonly property color foreground: Skin.on ? Skin.p.ink : Commons.Color.foreground
  readonly property color background: Skin.on ? Skin.p.case : Commons.Color.background
  readonly property color accent: Skin.on ? Skin.p.accent : Commons.Color.accent
  readonly property color muted: Skin.on ? Skin.p.dim : Commons.Color.muted
  readonly property color urgent: Skin.on ? Skin.p.bad : Commons.Color.urgent
  readonly property QtObject popups: QtObject {
    readonly property color background: Skin.on ? Skin.p.panel : Commons.Color.popups.background
    readonly property color border: Skin.on ? Skin.p.panelLine : Commons.Color.popups.border
  }
}
