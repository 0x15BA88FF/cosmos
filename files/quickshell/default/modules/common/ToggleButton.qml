import QtQuick

import "../../config"

// Circular toggle button: dim circle when off, solid accent circle with a
// contrasting icon when on
Item {
    id: root

    property string icon: ""

    property int iconSize: 16

    property bool active: false

    // Accent the circle takes while active; defaults to the island's
    // monochrome active styling (white circle, black icon)
    property color activeColor: Config.foregroundColor

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24

    // Press feedback shrinks the button instead of tinting the bg
    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.active ? root.activeColor : Qt.alpha(Config.foregroundColor, 0.15)
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    Icon {
        name: root.icon
        size: root.iconSize
        anchors.centerIn: parent
        color: root.active ? Config.backgroundColor : Config.foregroundColor
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
