import QtQuick
import "."

// On top of the windows while a name is asked for: a press beside the field takes the question back
// and still does what it was meant for. It keeps no press for itself.
Item {
  id: root
  property var model: null
  // The line with the field and its keys.
  property Item zone: null
  PointHandler {
    target: null
    acceptedButtons: Qt.AllButtons
    enabled: !!root.model && root.model.naming
    onActiveChanged: {
      if (!active || !root.model || !root.zone) return
      var at = root.zone.mapFromItem(root, point.pressPosition)
      if (!root.zone.visible || !root.zone.contains(at)) root.model.cancelNaming()
    }
  }
}
