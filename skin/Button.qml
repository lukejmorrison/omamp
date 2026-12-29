import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui
import "."

// The kit's button. A skin draws its own face over it and leaves the clicks,
// tooltip, focus and keyboard cursor to the kit.
Ui.Button {
  id: root
  // "key", "go" (play), "cap" (previous/next), "icon", "nav", "heart" or "" to
  // choose from the button's content.
  property string skinKind: ""
  property string skinIcon: ""
  property bool skinLit: false
  property bool skinOnList: false
  // Stands on the row of the song that plays, when a skin gives that row its own ink.
  property bool skinOnNow: false
  // Stands in a frame's head bar.
  property bool skinOnBar: false
  // Marks the selected entry with the skin's arrow instead of its icon.
  property bool skinPointer: false
  property bool skinWarn: false
  // The name of a whole picture for this key (Skin.keyArt); its sign is part of it.
  property string skinPicture: ""
  readonly property bool skinPictured: Skin.keyArt(skinPicture) !== null
  readonly property string face: skinKind || (leftAlign ? "nav" : (text !== "" ? "key" : "icon"))
  // One of the player's own switches, which a skin can stand on keys with a lamp (`slices.toggle`).
  property bool skinToggle: false
  readonly property bool skinKeyed: skinToggle && face === "icon" && text === "" && Skin.has("toggle")
  // A key beside the main ones, which a skin can hold back (`slices.quiet`).
  property bool skinQuiet: false
  readonly property bool skinHushed: skinQuiet && face === "key" && Skin.has("quiet")
  // A key that cannot be used can have a dark face of its own (`slices.off`) instead of fading.
  readonly property bool skinOff: !skinPictured && !enabled && Skin.has("off") && (skinFramed || skinKeyed)
  // A chosen tab or switch, drawn like the selected sidebar entry.
  readonly property bool skinChosen: face === "key" && text !== "" && selected
  // The face's size while a springy skin moves it; 1 otherwise.
  readonly property real skinPop: skinLoader.item ? skinLoader.item.pop : 1
  readonly property bool skinFramed: ["key", "go", "cap"].indexOf(face) >= 0

  // Suppress Ui.Button's standalone ToolTip popup (delay: 400 is ignored on standalone
  // QQC2 ToolTip items and spawns Wayland popups immediately on hover/click, eating clicks).
  Binding { target: root; property: "tooltipText"; value: "" }

  // These stay outside the loaded face so each one gives the kit's own value
  // back when the skin turns off. The border is null, not Border.none(): Qt does
  // not put a property back after a binding has given it an object.
  Binding { target: root; property: "foreground"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "accent"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "color"; value: "transparent"; when: Skin.on }
  Binding { target: root; property: "borderSpec"; value: null; when: Skin.on }
  Binding { target: root; property: "scale"; value: 1; when: Skin.on }
  Binding { target: root; property: "implicitWidth"
    value: root.face === "nav" ? 27 * Skin.u + skinLoader.labelWidth + 8 * Skin.u
      : root.text && root.face === "icon" ? skinLoader.contentWidth + 4 * Skin.u
      : root.text ? skinLoader.contentWidth + 20 * Skin.u : 24 * Skin.u; when: Skin.on }
  readonly property int keyHigh: Skin.pack && Skin.pack.keyHigh || 26
  readonly property int goHigh: Skin.pack && Skin.pack.goHigh || 32
  Binding { target: root; property: "implicitHeight"
    value: (root.face === "go" ? root.goHigh : root.face === "cap" ? 26 : root.face === "key" ? root.keyHigh : 24) * Skin.u; when: Skin.on }
  Binding { target: root; property: "opacity"; value: 0.45; when: Skin.on && !root.enabled && !root.skinOff && !root.skinPictured }

  Loader {
    id: skinLoader
    readonly property real labelWidth: item ? item.labelWidth : 0
    readonly property real contentWidth: item ? item.contentWidth : 0
    anchors.fill: parent
    active: Skin.on
    sourceComponent: Item {
      id: skinFace
      readonly property string icon: root.skinIcon || root.iconText
      // Play without a word on it can have a round face of its own (`slices.orb`).
      readonly property bool orb: root.face === "go" && root.text === "" && Skin.has("orb")
      // A pressed pixel key changes its ink and moves its sign, not itself.
      readonly property bool sunk: Skin.crisp && press.pressed && root.enabled && (root.skinFramed || root.skinKeyed)
      readonly property real sink: sunk ? Skin.artUnit : 0
      readonly property string sunkInk: root.face === "go" ? (Skin.p.goDownInk || Skin.p.goInk || "") : (Skin.p.keyDownInk || "")
      readonly property color ink: sunk && sunkInk !== "" ? sunkInk : root.skinOff ? Skin.p.offInk || Skin.p.dim : root.skinHushed ? Skin.p.quietInk || Skin.p.keyInk
        : orb && Skin.p.orbInk ? Skin.p.orbInk : root.face === "go" ? Skin.p.goInk
        : root.face === "cap" ? Skin.p.capInk
        : root.skinKeyed ? root.selected && Skin.p.chosenInk || Skin.p.keyInk
        : root.skinChosen ? (Skin.has("chosen") ? Skin.p.chosenInk || Skin.p.keyInk : Skin.p.selInk)
        : root.face === "key" ? Skin.p.keyInk
        : root.face === "nav" ? (root.selected || hover.hovered && Skin.has("navOver") ? Skin.p.selInk : root.skinLit ? Skin.p.accent : Skin.p.ink)
        : root.skinOnBar ? Skin.p.barInk
        : root.skinOnNow ? (hover.hovered || root.skinLit || root.selected ? Skin.p.nowInk : Skin.p.nowDim)
        : root.skinLit || root.selected ? (root.skinOnList ? Skin.p.listAccent : Skin.p.accent)
        : (hover.hovered ? (root.skinOnList ? Skin.p.listInk : Skin.p.ink)
          : (root.skinOnList ? Skin.p.listDim : Skin.p.dim))
      readonly property string shadow: root.skinOff || root.skinHushed ? "" : root.face === "go" ? Skin.p.goShadow
        : root.face === "cap" ? Skin.p.capShadow
        : root.face === "key" && !root.skinChosen ? Skin.p.keyShadow
        : root.skinOnBar ? Skin.p.barShadow : ""
      readonly property real labelWidth: label.implicitWidth
      readonly property real contentWidth: (icon ? 16 * Skin.u : 0)
        + (icon && root.text ? 5 * Skin.u : 0) + (root.text ? label.implicitWidth : 0)

      // The kit's own label and fill go quiet under the drawn face.

      readonly property int tight: Skin.springy && root.face === "nav" ? 3 : 0
      readonly property real pop: spring.item ? spring.item.pop : 1

      HoverHandler { id: hover }
      Loader {
        id: spring
        active: Skin.springy
        sourceComponent: Spring {
          over: hover.hovered && root.enabled
          down: press.pressed && root.enabled
          // Four in a hundred cannot be seen on a bare sign.
          lift: root.face === "icon" || root.face === "heart" ? 1.12 : 1.04
        }
      }

      Item {
        id: art
        // Room for a wide entry to grow inside a list that cuts off its edges.
        x: skinFace.tight * Skin.u
        width: parent.width - 2 * x
        height: parent.height
        y: press.pressed && !Skin.crisp && !Skin.springy && !(Skin.mechanical && !Skin.motion) ? Skin.u : 0
        scale: skinFace.pop

        Loader {
          anchors.fill: parent
          anchors.margins: -6 * Skin.u
          active: Skin.springy && (root.skinFramed || root.face === "nav")
          sourceComponent: NineSlice {
            opacity: spring.item ? spring.item.light : 0
            visible: opacity > 0
            art: Skin.mode + (root.face === "go" ? "-glowgo" : root.face === "nav" ? "-glownav" : "-glow")
            slice: root.face === "go" ? 21 : root.face === "nav" ? 17 : 18
          }
        }
        // A skin can give the entries that are not chosen a face too.
        Loader {
          anchors.fill: parent
          active: root.face === "nav" && Skin.has("nav")
          sourceComponent: NineSlice {
            visible: !root.selected
            art: Skin.mode + "-nav"
            slice: Skin.slice("nav", 5)
          }
        }

        // Or only the one under the pointer, which then lights up as a whole.
        Loader {
          anchors.fill: parent
          active: root.face === "nav" && Skin.has("navOver")
          sourceComponent: NineSlice {
            visible: !root.selected && opacity > 0
            opacity: spring.item ? Math.min(1, spring.item.light * 1.9) : hover.hovered ? 1 : 0
            art: Skin.mode + "-navover"
            slice: Skin.slice("navOver", 5)
          }
        }

        Loader {
          anchors.fill: parent
          active: !root.skinOff && !root.skinPictured && (root.skinKeyed || root.skinChosen && Skin.has("chosen"))
          sourceComponent: NineSlice {
            art: Skin.mode + (root.skinChosen ? "-chosen" : root.skinKeyed && press.pressed ? "-toggledown" : "-toggle")
              + (root.skinKeyed && root.selected ? "on" : "")
            slice: Skin.slice(root.skinChosen ? "chosen" : "toggle", 5)
          }
        }
        NineSlice {
          anchors.fill: parent
          visible: !root.skinPictured && (root.skinOff || (root.skinFramed && !(root.skinChosen && Skin.has("chosen"))) || (root.face === "nav" && root.selected))
          art: root.skinOff ? Skin.mode + "-off" : root.skinHushed ? Skin.mode + "-quiet" : skinFace.orb ? Skin.mode + "-orbgo" : root.face === "go" ? Skin.p.go
            : root.face === "cap" ? Skin.mode + "-cap"
            : root.face === "nav" || root.skinChosen ? Skin.mode + "-on" : Skin.mode + "-key"
          slice: root.skinOff ? Skin.slice("off", 5) : root.skinHushed ? Skin.slice("quiet", 5) : skinFace.orb ? Skin.slice("orb", 5) : root.face === "go" ? Skin.slice("go", 5) : root.face === "cap" ? Skin.slice("cap", 7)
            : root.face === "nav" || root.skinChosen ? Skin.slice("on", 5) : Skin.slice("key", 5)
        }
        // A mechanical key changes its whole face: an edge under the pointer, a dent when pressed.
        Loader {
          anchors.fill: parent
          active: Skin.mechanical && !root.skinPictured && root.skinFramed && !root.skinChosen && root.enabled
          sourceComponent: NineSlice {
            visible: hover.hovered || press.pressed
            art: Skin.mode + (root.face === "go" ? "-go" : root.skinHushed ? "-quiet" : "-key") + (press.pressed ? "down" : "over")
            slice: root.face === "go" ? Skin.slice("go", 5) : root.skinHushed ? Skin.slice("quiet", 5) : Skin.slice("key", 5)
          }
        }
        // The player's Play can carry a lamp that burns while music plays (`slices.goLamp`).
        Loader {
          anchors.fill: parent
          active: root.face === "go" && !root.skinPictured && root.text === "" && Skin.has("goLamp")
          sourceComponent: NineSlice {
            visible: root.selected && root.enabled
            art: Skin.mode + "-golamp"
            slice: Skin.slice("goLamp", 5)
          }
        }
        Rectangle {
          anchors.fill: parent
          visible: (root.face === "nav" && !root.selected || root.skinFramed) && hover.hovered && !root.skinPictured
          anchors.margins: root.skinFramed ? 2 * Skin.u : 0
          radius: Skin.corner(height / 2)
          color: root.skinFramed ? Skin.p.keyHover || "#14ffffff" : Skin.p.navHover || "#2e80a08c"
        }
        Loader {
          anchors.fill: parent
          active: root.skinPictured
          sourceComponent: PixelArt {
            source: Skin.modeArt("t-" + root.skinPicture + (root.selected && Skin.pack.keys[root.skinPicture][2] ? "-on" : "") + (press.pressed && root.enabled ? "-down" : ""))
          }
        }
        Text {
          id: glyph
          visible: !root.skinPictured && skinFace.icon !== "" && root.face !== "heart"
            && !(root.skinPointer && root.selected)
          // An icon the skin's font lacks comes from another font, wider and
          // taller than the 16 pixel box; center it there so labels line up.
          readonly property real slot: root.face === "nav" ? (5 - skinFace.tight) * Skin.u
            : Math.round((parent.width - skinFace.contentWidth) / 2 / Skin.u) * Skin.u
          readonly property bool known: implicitWidth <= 16 * Skin.u + 1 && implicitHeight <= 16 * Skin.u + 1
          x: slot + skinFace.sink + (known ? 0 : Math.round((16 * Skin.u - implicitWidth) / 2))
          y: skinFace.sink + (known ? Math.round((parent.height / Skin.u - 16) / 2) * Skin.u
            : Math.round((parent.height - implicitHeight) / 2))
          text: skinFace.icon
          // Letters drawn for one size only look rough at any other.
          renderType: Skin.springy ? Text.CurveRendering : Text.NativeRendering
          textFormat: Text.PlainText
          color: skinFace.ink
          skinShadow: skinFace.shadow
          font.family: Skin.family
          font.pixelSize: Style.iconSize
        }
        Text {
          id: label
          readonly property bool useKeyFont: root.skinFramed && Skin.keyFamily !== ""
          visible: root.text !== ""
          x: root.face === "nav" ? (27 - skinFace.tight) * Skin.u
            : skinFace.sink + glyph.slot + (skinFace.icon ? 21 * Skin.u : 0)
          y: skinFace.sink + (useKeyFont
            ? Math.round((parent.height - implicitHeight) / 2 / Skin.u) * Skin.u
            : Math.round((parent.height / Skin.u - 16) / 2) * Skin.u)
          width: Math.max(0, Math.min(implicitWidth, parent.width - x
            - (root.face === "nav" ? Skin.has("navOver") ? 12 - skinFace.tight : 4 - skinFace.tight : 2) * Skin.u))
          text: root.text
          renderType: Skin.springy ? Text.CurveRendering : Text.NativeRendering
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: skinFace.ink
          skinShadow: skinFace.shadow
          font.family: useKeyFont ? Skin.keyFamily : Skin.family
          font.pixelSize: useKeyFont ? (Skin.pack.keyFontUnits || 8) * (Skin.crisp ? Skin.artUnit : Skin.u) : Style.textSize
          font.hintingPreference: useKeyFont ? Font.PreferNoHinting : Font.PreferDefaultHinting
          font.bold: useKeyFont ? false : (root.face === "nav" ? root.selected || root.skinLit
            : root.skinFramed && (Skin.p.keyBold === true || root.face === "go" && Skin.p.goBold === true))
        }
        Image {
          visible: root.face === "heart"
          source: root.face !== "heart" ? "" : root.skinLit ? Skin.art("heart")
            : Skin.modeArt(root.skinOnNow ? "heartn" : "hearto")
          smooth: Skin.soft
          width: 15 * Skin.u
          height: 13 * Skin.u
          x: Math.round((parent.width / Skin.u - 15) / 2) * Skin.u
          y: Math.round((parent.height / Skin.u - 13) / 2) * Skin.u
        }
        Image {
          visible: root.skinPointer && root.selected
          source: root.skinPointer ? Skin.modeArt("cur") : ""
          smooth: Skin.soft
          width: Skin.crisp ? implicitWidth * Skin.artUnit : 8 * Skin.u
          height: Skin.crisp ? implicitHeight * Skin.artUnit : 14 * Skin.u
          x: (9 - skinFace.tight) * Skin.u
          y: Skin.crisp ? Math.round((parent.height - height) / 2 / Skin.u) * Skin.u : 5 * Skin.u
        }
        Rectangle {
          visible: root.face === "icon" && root.selected && !root.skinKeyed
          x: Math.round((parent.width / Skin.u - 4) / 2) * Skin.u
          y: parent.height - 2 * Skin.u
          width: 4 * Skin.u
          height: 2 * Skin.u
          radius: Skin.smooth ? Skin.u : 0
          color: skinFace.ink
        }
      }
      Rectangle {
        anchors.fill: parent
        visible: Skin.keys && root.hasCursor || root.focusable && root.activeFocus
          || root.skinWarn
        color: "transparent"
        radius: Skin.corner(Math.min(height / 2, 15 * Skin.u))
        border.width: 2 * Skin.u
        border.color: Skin.p.focus
      }
      // Watches the press without taking it from the kit's own area.
      PointHandler { id: press; readonly property bool pressed: active && hover.hovered }
    }
  }
}
