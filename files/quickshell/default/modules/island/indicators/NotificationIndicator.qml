import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    readonly property int count: NotificationService.count
    readonly property bool dnd: NotificationService.dnd
    readonly property bool hasNotifications: count > 0
    readonly property bool hasCritical: NotificationService.hasCritical

    readonly property color circleColor: dnd ? Qt.alpha(Config.foregroundColor, 0.9)
                                            : hasCritical ? Config.dangerColor
                                                          : Config.blueColor
    readonly property color textColor: dnd ? Config.backgroundColor : "white"

    implicitWidth: 24
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.hasNotifications ? root.circleColor
                                     : Qt.alpha(Config.foregroundColor, 0.15)

        Behavior on color { ColorAnimation { duration: 200 } }

        // Pulse while a critical notification is pending: dip to 80% size
        // and back
        SequentialAnimation on scale {
            running: root.hasCritical
            loops: Animation.Infinite
            alwaysRunToEnd: true

            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 0.8; duration: 600; easing.type: Easing.InOutQuad }
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.count > 99 ? "99+" : String(root.count)
        color: root.textColor
        font { bold: true; pixelSize: root.count > 99 ? 10 : 12 }
    }

    Tooltip {
        text: root.dnd
            ? "Do not disturb"
            : !root.hasNotifications
                ? "No notifications"
                : root.count === 1 ? "1 notification"
                    : "%1 notifications".arg(root.count)
    }
}
