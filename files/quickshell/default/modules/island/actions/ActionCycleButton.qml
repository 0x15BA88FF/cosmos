import QtQuick

import "../../../config"

// A button that shows the value it holds and steps to the next one when
// clicked: a dim "off" label when the value is the inert one, a solid circle
// carrying the value when it is not.
//
// This was TimerButton, declared inside ActionsView and used for the two
// capture delays. It is the one control in the actions row that is not a plain
// button or toggle, which is why "cycle" is a kind of its own — the alternative
// was the catalogue describing a delay as four mutually exclusive toggles.
//
// It renders a label and knows nothing about seconds: what the text says is the
// node's business (`IslandAction.valueText`).
Item {
    id: root

    // What the circle reads.
    property string text: ""

    // Whether the value is a set one. Off is dim and quiet; set is solid, the
    // same way a toggle shows itself lit.
    property bool on: false

    property bool interactive: true

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24

    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.on ? Config.foregroundColor
            : Qt.alpha(Config.foregroundColor, 0.15)
        Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
    }

    Text {
        anchors.centerIn: parent

        // A set value is the thing being read, so it gets the larger type; the
        // off label is a state, not a number.
        font.pixelSize: root.on ? 10 : 8
        font.bold: true
        color: root.on ? Config.backgroundColor : Config.foregroundColor
        text: root.text
    }

    MouseArea {
        id: area

        anchors.fill: parent
        visible: root.interactive
        cursorShape: Qt.PointingHandCursor

        onClicked: root.clicked()
    }
}
