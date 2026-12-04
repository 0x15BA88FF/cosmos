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
    signal rightClicked()
    signal middleClicked()
    signal longClicked()

    // Opt-in long press: views that connect onLongClicked set this true so a
    // held left click fires the long action instead of a normal click
    property bool longClickEnabled: false

    implicitWidth: 24
    implicitHeight: 24

    // Press feedback shrinks the button instead of tinting the bg
    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.active ? root.activeColor : Qt.alpha(Config.foregroundColor, 0.15)
        Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
    }

    Icon {
        name: root.icon
        size: root.iconSize
        anchors.centerIn: parent
        color: root.active ? Config.backgroundColor : Config.foregroundColor
        Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        property bool longFired: false

        onPressed: longFired = false
        onCanceled: longFired = false

        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton && root.longClickEnabled) {
                longFired = true;
                root.longClicked();
            }
        }

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else if (mouse.button === Qt.MiddleButton)
                root.middleClicked();
            else if (!longFired)
                root.clicked();
            longFired = false;
        }
    }
}
