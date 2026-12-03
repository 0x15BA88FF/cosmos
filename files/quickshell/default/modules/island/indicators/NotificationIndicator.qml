import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    signal clicked()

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

    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    // Pulse scale for the badge while a critical notification is pending.
    //
    // Kept as its own property, dipping *first* and returning to 1.0 last, and
    // reset explicitly when the pulse stops. An `on scale` animation owns the
    // property it drives, and this sequence used to run 1.0 -> 0.8 with
    // `alwaysRunToEnd`: stopping it completed the loop on the dip, so once the
    // critical notification cleared the badge stayed permanently at 80% and
    // the indicator just looked smaller than its neighbours (DI-040). Same
    // shape as Gauge.glowAmount, which solved this already.
    property real pulseScale: 1

    SequentialAnimation on pulseScale {
        running: root.hasCritical
        loops: Animation.Infinite

        NumberAnimation { to: 0.8; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { to: 1.0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }

    onHasCriticalChanged: if (!root.hasCritical) root.pulseScale = 1

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        scale: root.pulseScale
        color: root.hasNotifications ? root.circleColor
                                     : Qt.alpha(Config.foregroundColor, 0.15)

        Behavior on color { ColorAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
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
