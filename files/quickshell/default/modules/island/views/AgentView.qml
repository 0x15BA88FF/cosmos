import QtQuick

import "../../common"
import "../../../config"

Item {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        // Rows only manage x, so center vertically against the taller icon
        Text {
            y: (parent.height - height) / 2
            font.bold: true
            font.pixelSize: 12
            color: Config.foregroundColor
            text: "Agent"
        }
    }

    Tooltip { text: "AI agent" }
}
