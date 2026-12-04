import QtQuick

import "../common"
import "../../config"

// Rounded application badge for a notification card. Uses the notification's
// app icon, then its desktop entry. Resolution and the missing-artwork fallback
// go through AppIcon so notifications get the same real default as the launcher
// instead of Qt's purple-and-black broken-image placeholder.
Item {
    id: root

    property var notification: null

    property int size: 32

    implicitWidth: size
    implicitHeight: size

    readonly property var info: root.notification || ({})

    readonly property string iconName: (root.info.appIcon || "") !== ""
        ? String(root.info.appIcon)
        : String(root.info.desktopEntry || "")

    Rectangle {
        anchors.fill: parent
        radius: root.size * 0.3
        color: Qt.alpha(Config.foregroundColor, 0.09)
    }

    AppIcon {
        anchors.fill: parent
        anchors.margins: 4
        entry: ({ icon: root.iconName })
    }
}
