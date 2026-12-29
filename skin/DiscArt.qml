import QtQuick
import QtQuick.Shapes
import Quickshell
import "."

// A cover pressed on a disc, for a skin with `artShape: "disc"`. The picture is one
// ring-shaped path, so what is behind really shows through the hole and no mask or
// extra layer is needed, however many rows are on screen. The skin's own `disc` art
// lies over it: rim, clear hub, groove and shine. Only the picture turns; the light
// stays where it is. `disc-blank` is the bare disc until a picture is there.
Item {
  id: root
  property Image picture: null
  // Set where the disc may turn (one player cover); `playing` turns it.
  property bool spins: false
  property bool playing: false
  // Keep the previous cover on screen while a new track's artwork loads so
  // switching songs never flashes disc-blank or white.
  property bool keepPrevious: false

  readonly property string targetSource: picture ? String(picture.source || "") : ""
  property int activeSlot: 0
  property bool hasBuffered: false
  property int pendingSlot: -1

  Timer {
    id: swapCommit
    interval: 34
    repeat: false
    onTriggered: {
      if (root.pendingSlot < 0) return
      var slot = root.pendingSlot
      root.pendingSlot = -1
      var buf = slot === 0 ? buf0 : buf1
      if (buf.status === Image.Ready && buf.implicitWidth > 0 && buf.implicitHeight > 0
          && String(buf.source) === root.targetSource && root.targetSource !== "") {
        root.activeSlot = slot
        root.hasBuffered = true
      }
    }
  }

  Image {
    id: buf0
    visible: false
    asynchronous: true
    cache: true
    sourceSize: root.picture ? root.picture.sourceSize : Qt.size(192, 192)
    onStatusChanged: {
      if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0
          && String(source) === root.targetSource && root.targetSource !== "") {
        if (!root.hasBuffered) {
          root.activeSlot = 0
          root.hasBuffered = true
        } else {
          root.pendingSlot = 0
          swapCommit.restart()
        }
      }
    }
  }
  Image {
    id: buf1
    visible: false
    asynchronous: true
    cache: true
    sourceSize: root.picture ? root.picture.sourceSize : Qt.size(192, 192)
    onStatusChanged: {
      if (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0
          && String(source) === root.targetSource && root.targetSource !== "") {
        if (!root.hasBuffered) {
          root.activeSlot = 1
          root.hasBuffered = true
        } else {
          root.pendingSlot = 1
          swapCommit.restart()
        }
      }
    }
  }

  function syncBuffer() {
    if (!keepPrevious) return
    var src = targetSource
    if (src === "") {
      swapCommit.stop()
      pendingSlot = -1
      buf0.source = ""
      buf1.source = ""
      hasBuffered = false
      return
    }
    var active = activeSlot === 0 ? buf0 : buf1
    if (hasBuffered && String(active.source) === src && active.status === Image.Ready) return
    var standby = hasBuffered ? (activeSlot === 0 ? buf1 : buf0) : buf0
    var standbySlot = standby === buf0 ? 0 : 1
    standby.source = src
    if (standby.status === Image.Ready && standby.implicitWidth > 0 && standby.implicitHeight > 0
        && String(standby.source) === src) {
      if (!hasBuffered) {
        activeSlot = standbySlot
        hasBuffered = true
      } else {
        pendingSlot = standbySlot
        swapCommit.restart()
      }
    }
  }
  onTargetSourceChanged: syncBuffer()
  onKeepPreviousChanged: syncBuffer()
  Component.onCompleted: syncBuffer()

  readonly property Image shownPicture: {
    if (keepPrevious) {
      var active = activeSlot === 0 ? buf0 : buf1
      if (hasBuffered && active.status === Image.Ready
          && active.implicitWidth > 0 && active.implicitHeight > 0)
        return active
    }
    return picture
  }
  readonly property bool loaded: !!shownPicture && shownPicture.status === Image.Ready
    && shownPicture.implicitWidth > 0 && shownPicture.implicitHeight > 0
  readonly property bool turning: spins && playing && loaded && Skin.motion
  readonly property alias angle: rotor.rotation

  readonly property var place: QsWindow.window
  readonly property real pixel: place && place.devicePixelRatio > 0 ? place.devicePixelRatio : Skin.dpr

  Image {
    anchors.fill: parent
    visible: !root.loaded
    source: Skin.modeArt("disc-blank")
    mipmap: true
  }

  Item {
    id: rotor
    anchors.fill: parent
    visible: root.loaded

    // Non-buffered single path (used for static list rows).
    Shape {
      id: directLabel
      anchors.fill: parent
      visible: !root.keepPrevious && root.loaded
      preferredRendererType: Shape.CurveRenderer
      readonly property real middle: width / 2
      readonly property real fit: visible
        ? width / Math.min(root.picture.implicitWidth, root.picture.implicitHeight) : 1
      ShapePath {
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillColor: "white"
        fillItem: directLabel.visible ? root.picture : null
        fillTransform: directLabel.visible ? PlanarTransform.fromAffineMatrix(directLabel.fit * root.pixel, 0, 0, directLabel.fit * root.pixel,
          (directLabel.width - root.picture.implicitWidth * directLabel.fit) / 2,
          (directLabel.height - root.picture.implicitHeight * directLabel.fit) / 2) : PlanarTransform.fromScale(1, 1, 1)
        PathAngleArc { centerX: directLabel.middle; centerY: directLabel.middle; radiusX: directLabel.width * 58.5 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        PathAngleArc { centerX: directLabel.middle; centerY: directLabel.middle; radiusX: directLabel.width * 9 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
      }
    }

    // Double-buffered shapes (used for Now Playing discs): the standby shape
    // uploads its texture underneath the active disc before flipping on top,
    // eliminating the 1-frame white fillColor blip and disc-blank flicker.
    Shape {
      id: shape0
      anchors.fill: parent
      readonly property bool ready: root.keepPrevious && buf0.status === Image.Ready
        && buf0.implicitWidth > 0 && buf0.implicitHeight > 0
      readonly property bool isFront: root.activeSlot === 0
      visible: ready && (isFront || root.pendingSlot === 0)
      z: isFront ? 2 : 1
      opacity: isFront ? 1 : 0.01
      preferredRendererType: Shape.CurveRenderer
      readonly property real middle: width / 2
      readonly property real fit: ready
        ? width / Math.min(buf0.implicitWidth, buf0.implicitHeight) : 1
      ShapePath {
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillColor: "white"
        fillItem: shape0.ready ? buf0 : null
        fillTransform: shape0.ready ? PlanarTransform.fromAffineMatrix(shape0.fit * root.pixel, 0, 0, shape0.fit * root.pixel,
          (shape0.width - buf0.implicitWidth * shape0.fit) / 2,
          (shape0.height - buf0.implicitHeight * shape0.fit) / 2) : PlanarTransform.fromScale(1, 1, 1)
        PathAngleArc { centerX: shape0.middle; centerY: shape0.middle; radiusX: shape0.width * 58.5 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        PathAngleArc { centerX: shape0.middle; centerY: shape0.middle; radiusX: shape0.width * 9 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
      }
    }

    Shape {
      id: shape1
      anchors.fill: parent
      readonly property bool ready: root.keepPrevious && buf1.status === Image.Ready
        && buf1.implicitWidth > 0 && buf1.implicitHeight > 0
      readonly property bool isFront: root.activeSlot === 1
      visible: ready && (isFront || root.pendingSlot === 1)
      z: isFront ? 2 : 1
      opacity: isFront ? 1 : 0.01
      preferredRendererType: Shape.CurveRenderer
      readonly property real middle: width / 2
      readonly property real fit: ready
        ? width / Math.min(buf1.implicitWidth, buf1.implicitHeight) : 1
      ShapePath {
        strokeWidth: -1
        fillRule: ShapePath.OddEvenFill
        fillColor: "white"
        fillItem: shape1.ready ? buf1 : null
        fillTransform: shape1.ready ? PlanarTransform.fromAffineMatrix(shape1.fit * root.pixel, 0, 0, shape1.fit * root.pixel,
          (shape1.width - buf1.implicitWidth * shape1.fit) / 2,
          (shape1.height - buf1.implicitHeight * shape1.fit) / 2) : PlanarTransform.fromScale(1, 1, 1)
        PathAngleArc { centerX: shape1.middle; centerY: shape1.middle; radiusX: shape1.width * 58.5 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        PathAngleArc { centerX: shape1.middle; centerY: shape1.middle; radiusX: shape1.width * 9 / 128; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
      }
    }
  }
  // One turn in twelve seconds. It stops where it is and goes on from there.
  FrameAnimation {
    running: root.turning
    onTriggered: rotor.rotation = (rotor.rotation + Math.min(0.1, frameTime) * 30) % 360
  }
  Image {
    anchors.fill: parent
    visible: root.loaded
    source: Skin.modeArt("disc")
    mipmap: true
  }
}
