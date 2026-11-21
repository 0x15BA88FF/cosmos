import QtQuick

import "../../config"

// Circular button holding an icon: tinted circle bg, shrinks while
// pressed for feedback
Item {
    id: root

    property string icon: ""

    property int iconSize: 16

    // Optional animated rotation for the icon, e.g. the tray chevron
    property real iconRotation: 0

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24

    // Press feedback shrinks the button instead of tinting the bg
    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(Config.foregroundColor, 0.15)
    }

    Icon {
        name: root.icon
        size: root.iconSize
        anchors.centerIn: parent
        color: Config.foregroundColor
        rotation: root.iconRotation
        Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
