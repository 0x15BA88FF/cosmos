import QtQuick

import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    implicitWidth: label.implicitWidth
    implicitHeight: 24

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
