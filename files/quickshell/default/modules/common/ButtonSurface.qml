import QtQuick

import "../../config"

// The clickable rounded background the island's buttons share: a circle
// when the host is square, a pill when it is wider (e.g. the clock). It
// fills its host and exposes clicked so the host can forward activation to
// the island's keyboard walk. Pins and tray app icons deliberately do not
// use it — they stay plain app artwork
Rectangle {
    id: root

    signal clicked()

    readonly property bool hovered: area.containsMouse
    readonly property bool pressed: area.pressed

    anchors.fill: parent
    radius: height / 2
    color: root.pressed ? Qt.alpha(Config.foregroundColor, 0.28)
         : root.hovered ? Qt.alpha(Config.foregroundColor, 0.22)
         : Qt.alpha(Config.foregroundColor, 0.15)

    Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
