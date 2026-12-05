import QtQuick

import "../../config"

// Circular toggle button: dim circle when off, solid accent circle with a
// contrasting icon when on
Item {
    id: root

    property string icon: ""

    property int iconSize: 16

    property bool active: false

    // Whether the button can be pressed. Opt-out, defaulting to true, so every
    // existing call site is unaffected.
    //
    // It gates `visible` on the MouseArea rather than `enabled`: a disabled
    // MouseArea is not reliably out of the input path, because Qt's
    // effective-enable propagation early-returns on a subtree that already
    // matches the new value (DI-008, agent guide §6 pitfall 1). `visible` is
    // also what the keyboard ring walks, so one property takes the button out
    // of the pointer's reach and the ring's together.
    property bool interactive: true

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
        visible: root.interactive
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
