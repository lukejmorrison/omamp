pragma Singleton
import QtQuick
import qs.Commons as Commons

// The shell's Style, with the skin's own sizes while a skin is on.
QtObject {
  id: root
  readonly property var base: Commons.Style
  readonly property bool on: Skin.on
  readonly property int cornerRadius: on ? 0 : base.cornerRadius
  readonly property int normalBorderWidth: base.normalBorderWidth
  readonly property real selectedFillAlpha: base.selectedFillAlpha
  readonly property real normalBorderAlpha: base.normalBorderAlpha
  readonly property real hoverFillAlpha: base.hoverFillAlpha
  readonly property real hoverBorderAlpha: base.hoverBorderAlpha
  readonly property bool reduceMotion: base.reduceMotion
  readonly property QtObject bar: base.bar

  // A pixel font has one size. A smooth skin can name a size for each step.
  readonly property var scale: Skin.smooth && Skin.pack.typeScale || ({})
  function step(name, usual) { return scale[name] ? Math.round(scale[name] * Skin.u) : usual }
  readonly property int textSize: on ? step("body", Math.round(16 * Skin.u)) : 0
  readonly property int iconSize: on ? step("icon", Math.round(16 * Skin.u)) : 0
  readonly property QtObject font: QtObject {
    readonly property string family: root.on ? Skin.family : root.base.font.family
    readonly property int caption: root.on ? root.step("caption", root.textSize) : root.base.font.caption
    readonly property int bodySmall: root.on ? root.step("bodySmall", root.textSize) : root.base.font.bodySmall
    readonly property int body: root.on ? root.step("body", root.textSize) : root.base.font.body
    readonly property int subtitle: root.on ? root.step("subtitle", root.textSize) : root.base.font.subtitle
    readonly property int title: root.on ? root.step("title", root.textSize) : root.base.font.title
    readonly property int displayLarge: root.on ? root.step("displayLarge", root.textSize * 2) : root.base.font.displayLarge
    readonly property int icon: root.on ? root.iconSize : root.base.font.icon
    readonly property int iconLarge: root.on ? root.iconSize : root.base.font.iconLarge
  }
  readonly property QtObject spacing: QtObject {
    readonly property int controlPaddingX: root.on ? Skin.px(8) : root.base.spacing.controlPaddingX
    readonly property int labelGap: root.on ? 0 : root.base.spacing.labelGap
  }

  function space(px) {
    return on ? (px > 0 ? Skin.px(Math.max(1, px)) : 0) : base.space(px)
  }
  function duration(ms) { return base.duration(ms) }
  function normalFillFor(f, a, u) { return base.normalFillFor(f, a, u) }
  function hoverFillFor(f, a, u) { return base.hoverFillFor(f, a, u) }
  function selectedFillFor(f, a, u) { return base.selectedFillFor(f, a, u) }
  function selectedStateColor(f, a, u) { return base.selectedStateColor(f, a, u) }
}
