import QtQuick

// A nine-slice sprite drawn at `unit` per art pixel, corners never scaled.
Item {
  id: root
  property string art: ""
  property int slice: 6
  property int sliceTop: slice
  property int sliceRight: slice
  property int sliceBottom: slice
  property int sliceLeft: slice
  // A textured middle repeats; stretching it would smear the pattern.
  property bool tile: false
  // Repeats from side to side only, so a shaded middle can still stretch down.
  property bool across: false
  property real unit: Skin.crisp ? Skin.artUnit : Skin.u
  // A smooth skin's art is finer than one pixel to a unit and fits any width.
  readonly property int fine: Skin.artScale
  function whole(size) { return Skin.smooth ? size / unit * fine : Math.round(size / unit) }

  // What scrolls stays between the pixels, or it would tremble.
  property bool settled: true
  Loader { id: even; active: Skin.crisp && root.settled; sourceComponent: Settle { of: root } }

  BorderImage {
    x: even.item ? even.item.dx : 0
    y: even.item ? even.item.dy : 0
    width: root.whole(root.width + (even.item ? even.item.farX - even.item.dx : 0))
    height: root.whole(root.height + (even.item ? even.item.farY - even.item.dy : 0))
    scale: root.unit / root.fine
    transformOrigin: Item.TopLeft
    source: Skin.art(root.art)
    smooth: Skin.soft
    border.top: root.sliceTop * root.fine
    border.right: root.sliceRight * root.fine
    border.bottom: root.sliceBottom * root.fine
    border.left: root.sliceLeft * root.fine
    horizontalTileMode: root.tile ? BorderImage.Repeat : BorderImage.Stretch
    verticalTileMode: root.tile && !root.across ? BorderImage.Repeat : BorderImage.Stretch
  }
}
