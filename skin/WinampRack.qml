import QtQuick
import "."
import ".."

// The same windows in one tile: NOW PLAYING and the player on top, everything else below. Lyrics and
// visualizers stand beside the list in a wide tile and above it in a narrow one.
FocusScope {
  id: root
  property var model: null
  readonly property real unit: Skin.winampUnit(width, height, true)
  readonly property real deckWide: 275 * unit
  readonly property bool rolled: Skin.winampShadeMain || Skin.winampShadeArt
  readonly property real head: Math.round((rolled ? 14 : 116) * unit * Skin.dpr) / Skin.dpr
  // A cover needs about as much room as this; below it the player stands alone.
  readonly property bool room: width - deckWide >= 95 * unit
  readonly property bool withArt: Skin.winampShowArt && room
  // The equalizer under the player. In a low window it rolls up by itself, and then steps
  // aside, so the list keeps its room.
  readonly property real under: height - head - (Skin.winampShowPl && !Skin.winampShadePl ? Skin.wpx(190) : 0)
  readonly property bool withEq: Skin.winampShowEq && under >= 14 * unit
  readonly property bool eqRolled: Skin.winampShadeEq || under < 116 * unit
  readonly property real eqHead: !withEq ? 0 : Math.round((eqRolled ? 14 : 116) * unit * Skin.dpr) / Skin.dpr
  readonly property real topHigh: head + eqHead
  // Beside an open equalizer the rolled-up cover leaves a gap.
  readonly property bool gap: withArt && rolled && eqHead > 0

  // What is left below the top, and how the list and the wide window share it.
  readonly property real below: Math.max(0, height - topHigh)
  readonly property real strip: Math.round(14 * unit * Skin.dpr) / Skin.dpr
  readonly property bool listed: Skin.winampShowPl && !Skin.winampShadePl
  readonly property real listStrip: Skin.winampShowPl && Skin.winampShadePl ? strip : 0
  readonly property bool full: !!model && model.stageFull && Skin.winampShowStage
  readonly property bool aside: Skin.winampShowStage && !Skin.winampShadeStage && listed && width >= Skin.wpx(860) && below >= 100 * unit
  // Too low for both, it rolls up by itself.
  readonly property real spare: listed ? below - Skin.wpx(190) : below - listStrip
  readonly property bool stageRolled: Skin.winampShadeStage || !aside && !full && spare < Math.max(100 * unit, Skin.wpx(130))
  readonly property bool withStage: Skin.winampShowStage && below >= strip
  readonly property real stageWide: aside ? Math.round(width * 0.54 * Skin.dpr) / Skin.dpr : width
  readonly property real stageHigh: !withStage ? 0 : stageRolled ? strip : aside ? below
    : Math.round((listed ? Math.min(spare, Math.max(below * 0.5, Skin.wpx(150))) : below - listStrip) * Skin.dpr) / Skin.dpr
  readonly property real listTop: topHigh + (aside ? 0 : stageHigh)

  function shadeTop() { var on = !rolled; Skin.setWinamp({ winampShadeMain: on, winampShadeArt: on }) }
  // One key rolls both here; loose, each has its own. Even them out once the change has settled.
  function even() { if (Skin.winampShadeMain !== Skin.winampShadeArt) Skin.setWinamp({ winampShadeMain: rolled, winampShadeArt: rolled }) }
  onRolledChanged: Qt.callLater(even)
  Component.onCompleted: Qt.callLater(even)

  focus: true
  Keys.onPressed: function(event) {
    event.accepted = menu.key(event) || root.model.key(event) || !root.model.lyricsPrompt && !root.full && Skin.winampShowPl && low.key(event)
  }

  Rectangle { anchors.fill: parent; color: Skin.worn.list }
  WinampArtModule {
    visible: root.withArt
    model: root.model
    unit: root.unit
    width: root.width - root.deckWide
    height: root.rolled ? root.head : root.topHigh
    shaded: root.rolled
    onShadeClicked: root.shadeTop()
    onCloseClicked: Skin.setWinamp({ winampShowArt: false })
  }
  WinampFrame {
    visible: (!root.withArt || root.gap) && root.room
    unit: root.unit
    keys: false
    shaded: height < 28 * root.unit
    y: root.gap ? root.head : 0
    width: root.width - root.deckWide
    height: root.topHigh - y
    WinampBars {
      visible: !parent.shaded && root.room
      unit: 4 * root.unit
      count: Math.max(1, Math.floor((parent.width - 32 * root.unit) / (16 * root.unit)))
      x: Math.round((parent.width - width) / 2 * Skin.dpr) / Skin.dpr
      y: 28 * root.unit
      playing: root.model && root.model.sounding
    }
  }
  WinampLiveDeck {
    model: root.model
    unit: root.unit
    shaded: root.rolled
    x: root.room ? root.width - width : Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    onShadeClicked: root.shadeTop()
  }
  WinampEqModule {
    visible: root.withEq
    model: root.model
    unit: root.unit
    shaded: root.eqRolled
    x: root.room ? root.width - width : Math.round((root.width - width) / 2 * Skin.dpr) / Skin.dpr
    y: root.head
    onShadeClicked: Skin.setWinamp({ winampShadeEq: !Skin.winampShadeEq })
    onCloseClicked: Skin.setWinamp({ winampShowEq: false })
  }
  WinampBrowserModule {
    id: low
    visible: Skin.winampShowPl
    model: root.model
    unit: root.unit
    y: root.listTop
    width: root.aside ? root.width - root.stageWide : root.width
    height: shaded ? root.strip : root.height - root.listTop
    onShadeClicked: Skin.setWinamp({ winampShadePl: !Skin.winampShadePl })
    onCloseClicked: Skin.setWinamp({ winampShowPl: false })
  }
  WinampFrame {
    readonly property real from: root.listTop + (Skin.winampShowPl ? low.height : 0)
    visible: (!Skin.winampShowPl || Skin.winampShadePl) && root.height - from >= 1
    unit: root.unit
    keys: false
    y: from
    width: root.width
    height: root.height - from
    WinampBars {
      visible: parent.visible
      unit: Math.max(1, Math.floor((parent.width - 40 * root.unit) / 76 / root.unit)) * root.unit
      anchors.horizontalCenter: parent.horizontalCenter
      y: parent.height - height - 16 * root.unit
      playing: root.model && root.model.sounding
    }
  }
  WinampStageModule {
    visible: root.withStage || root.full
    model: root.model
    unit: root.unit
    shaded: root.stageRolled && !root.full
    x: root.full ? 0 : root.width - root.stageWide
    y: root.full ? 0 : root.topHigh
    width: root.full ? root.width : root.stageWide
    height: root.full ? root.height : root.stageHigh
    onShadeClicked: Skin.setWinamp({ winampShadeStage: !Skin.winampShadeStage })
    onCloseClicked: Skin.setWinamp({ winampShowStage: false })
    onFullClicked: root.model.stageFull = !root.model.stageFull
  }
  WinampDrop { height: low.visible ? root.listTop : root.height; width: root.width; unit: root.unit; model: root.model; place: "main" }
  WinampDrop { visible: low.visible; x: low.x; y: low.y; width: low.width; height: low.height; unit: root.unit; model: root.model; place: "pl" }
  WinampLyricsPrompt { model: root.model; unit: root.unit; anchors.fill: parent }
  WinampAway { anchors.fill: parent; z: 1; model: root.model; zone: low.nameZone }
  WinampMenu { id: menu; z: 2; anchors.fill: parent; unit: root.unit; spec: root.model ? root.model.menu : null; onDone: root.model.menu = null }
  WinampCursor { id: pointer }
}
