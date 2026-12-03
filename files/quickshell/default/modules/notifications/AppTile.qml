import Quickshell
import Quickshell.Widgets
import QtQuick

import "../common"
import "../../config"

// Rounded application badge for a notification card. Uses the notification's
// app icon, then its desktop entry, with the generic executable icon as the
// last resort. Absolute paths are passed through as file URLs.
Item {
    id: root

    property var notification: null

    property int size: 32

    implicitWidth: size
    implicitHeight: size

    readonly property var info: root.notification || ({})

    readonly property string iconSource: {
        const icon = (root.info.appIcon || "") !== ""
            ? root.info.appIcon
            : (root.info.desktopEntry || "");

        if (!icon)
            return Quickshell.iconPath("application-x-executable");

        if (icon.startsWith("file:"))
            return icon;
        if (icon.startsWith("/"))
            return "file://" + icon;

        return Quickshell.iconPath(icon, "application-x-executable");
    }

    Rectangle {
        anchors.fill: parent
        radius: root.size * 0.3
        color: Qt.alpha(Config.foregroundColor, 0.09)
    }

    IconImage {
        id: image

        anchors.fill: parent
        anchors.margins: 4
        source: root.iconSource
        asynchronous: true
        visible: status === Image.Ready
    }

    Icon {
        anchors.centerIn: parent
        name: "bell"
        size: root.size - 12
        color: Qt.alpha(Config.foregroundColor, 0.45)
        visible: !image.visible
    }
}
