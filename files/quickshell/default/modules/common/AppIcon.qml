import Quickshell
import Quickshell.Widgets
import QtQuick

// Desktop-entry icon: falls back to the generic executable icon when the
// entry has no icon set or the icon name doesn't resolve, and to a "?"
// placeholder when even the fallback can't load
Item {
    id: root

    required property var entry

    implicitWidth: 24
    implicitHeight: 24

    IconImage {
        id: image

        source: Quickshell.iconPath(
            root.entry.icon || "application-x-executable",
            "application-x-executable"
        )
        anchors.fill: parent
        anchors.margins: 1
        visible: status == Image.Ready
        asynchronous: true
    }

    // Placeholder if even the fallback icon can't load
    Text {
        visible: !image.visible
        anchors.fill: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 14
        color: Qt.rgba(1, 1, 1, 0.4)
        text: "?"
    }
}
