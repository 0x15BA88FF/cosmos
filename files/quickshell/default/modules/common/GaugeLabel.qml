import QtQuick

import "../../config"

Item {
    id: root

    property string value: ""
    property string unit: ""
    property color color: Config.foreground
    property real valueSize: 12
    property real unitSize: valueSize * 0.74
    property real capHeight: 0.72

    implicitWidth: row.implicitWidth
    implicitHeight: valueSize * capHeight

    Row {
        id: row

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - valueText.baselineOffset

        Text {
            id: valueText

            text: root.value
            color: root.color
            font.pixelSize: root.valueSize
            font.weight: Font.Bold
        }

        Text {
            id: unitText

            text: root.unit
            color: root.color
            font.pixelSize: root.unitSize
            font.weight: Font.DemiBold
            y: valueText.baselineOffset - unitText.baselineOffset
        }
    }
}
