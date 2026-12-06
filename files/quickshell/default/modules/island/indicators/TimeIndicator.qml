import QtQuick

import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    signal clicked()

    implicitWidth: label.implicitWidth + 12
    implicitHeight: 24

    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    // Clickable, but no background pill: the time is a plain readout rather
    // than a filled button. The click opens the clock panel — the same contract
    // every other indicator in this row has, where a compact readout is the way
    // into the surface that expands on it.
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Text {
        id: label

        anchors.centerIn: parent

        font.bold: true
        font.pixelSize: 12
        color: Config.foregroundColor
        text: Qt.formatDateTime(ClockService.now, "hh:mm AP")
    }

    Tooltip {
        text: Qt.formatDateTime(ClockService.now, "dddd, MMMM d, yyyy")
    }
}
