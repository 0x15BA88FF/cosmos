import Quickshell
import Quickshell.Widgets
import QtQuick

import "../../config"

// Desktop-entry icon: falls back to the generic executable icon when the
// entry has no icon set or the icon name doesn't resolve, and to the island's
// own generic-application glyph when even that can't load.
//
// The last fallback used to be a "?" character, which read as an error rather
// than as an application — and plenty of entries legitimately ship no icon, or
// name one the current theme does not carry. A glyph in the island's own icon
// style is the honest answer: "an application, no artwork".
Item {
    id: root

    required property var entry

    implicitWidth: 24
    implicitHeight: 24

    IconImage {
        id: image

        source: Quickshell.iconPath(
            (root.entry && root.entry.icon) || "application-x-executable",
            "application-x-executable"
        )
        anchors.fill: parent
        anchors.margins: 1
        visible: status == Image.Ready
        asynchronous: true
    }

    Icon {
        visible: !image.visible
        anchors.centerIn: parent
        name: "app-window-mac"
        size: Math.round(Math.min(root.width, root.height) * 0.75)
        // Opaque colour, dimmed with opacity: Icon writes `color.toString()`
        // into the SVG's stroke, and a colour with alpha stringifies as
        // #AARRGGBB, which SVG does not read in that byte order
        color: Config.foregroundColor
        opacity: 0.5
    }
}
