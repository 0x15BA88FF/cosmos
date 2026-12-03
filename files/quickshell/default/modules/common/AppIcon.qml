import Quickshell
import Quickshell.Widgets
import QtQuick

import "../../config"

// Desktop-entry icon, with a real fallback for entries whose icon cannot be
// resolved — and plenty cannot: an entry may name no icon at all, or name one
// the current theme does not carry.
//
// The resolution has to be *checked* rather than delegated. `iconPath(name,
// fallback)` looks like the right call and is not: it returns a lazily
// resolved URL (`image://icon/<name>?fallback=<fallback>`) whichever way the
// lookup goes, so the image provider happily reports Ready and paints its own
// broken-image placeholder — a purple and black chequerboard. Measured here,
// `hasThemeIcon("application-x-executable")` is false as well, so even the
// conventional generic fallback resolves to nothing on this system.
//
// `iconPath(name, true)` instead returns "" when the icon does not exist,
// which is the only form that lets this component know it has to draw
// something itself.
Item {
    id: root

    required property var entry

    implicitWidth: 24
    implicitHeight: 24

    // The entry's icon, the generic executable icon, or "" when neither
    // resolves — in which case the glyph below stands in.
    readonly property string resolved: {
        const name = (root.entry && root.entry.icon)
            ? String(root.entry.icon) : "";

        if (name !== "") {
            // Entries can name an absolute path rather than a theme icon
            // (bundled apps, Steam games); those are not theme lookups.
            if (name.startsWith("/"))
                return "file://" + name;

            const path = Quickshell.iconPath(name, true);
            if (path !== "")
                return path;
        }

        return Quickshell.iconPath("application-x-executable", true);
    }

    IconImage {
        id: image

        source: root.resolved
        anchors.fill: parent
        anchors.margins: 1
        // Both terms matter: `resolved` catches an icon the theme does not
        // have, `status` catches one it has but cannot decode.
        visible: root.resolved !== "" && status === Image.Ready
        asynchronous: true
    }

    // Stands in for missing artwork. A glyph in the island's own icon style,
    // because the honest statement is "an application, no artwork" — the old
    // "?" placeholder read as an error instead.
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
