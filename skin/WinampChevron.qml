import QtQuick
import "."

// A solid arrow three picture pixels wide, stepped like the program's own.
Item {
  id: root
  property real unit: 1
  property color color: "white"
  property bool forward: false
  implicitWidth: 3 * unit
  implicitHeight: 5 * unit
  Repeater {
    model: 3
    Rectangle {
      required property int index
      x: (root.forward ? index : 2 - index) * root.unit
      y: index * root.unit
      width: root.unit
      height: (5 - 2 * index) * root.unit
      color: root.color
    }
  }
}
