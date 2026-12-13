import Quickshell.Io
import QtQuick

import "../config"

// An SVG from `../assets/icons`, recoloured on the way in.
//
// A copy of the island's `modules/common/Icon.qml`, and the icon set beside it
// is a copy of six files from the island's. The duplication is deliberate and
// the same trade the `Theme` singleton makes: a relative import out of this
// configuration and into `../default` would break the moment either tree moves,
// and the island's set is four hundred files the lock has no use for. Six
// icons and thirty lines is the cheaper of the two couplings.
//
// This is what replaced the hand-drawn `Canvas` chevron the input pill used to
// be the only mark on this screen — once the bottom bar wanted a user, a
// keyboard and a power glyph, drawing them each by hand stopped being cheaper
// than carrying a loader.
Item {
    id: root

    property string name: ""

    property int size: Theme.barIconSize

    property color color: Theme.foreground

    implicitWidth: size
    implicitHeight: size

    // Any alpha in `color`, carried by the item rather than by the stroke.
    //
    // This is not a refinement, it is the difference between a glyph and
    // nothing: `color.toString()` returns `#AARRGGBB` for a translucent colour
    // and plain `#RRGGBB` only for an opaque one, and `#AARRGGBB` is not a
    // colour any SVG parser knows — Qt drops the stroke and draws an empty box,
    // silently, with nothing in the log to say why. Every icon in this bar is
    // `Theme.mutedForeground`. Measured: the first run of the bar
    // rendered four empty pills.
    //
    // The island's own Icon has the same line and has never hit it, because
    // every colour it is handed is one of Config's opaque ones.
    readonly property color stroke:
        Qt.rgba(root.color.r, root.color.g, root.color.b, 1)

    opacity: root.color.a

    // The icons carry `#{color}` where a stroke colour belongs, so the glyph
    // is tinted by rewriting the source rather than by compositing over it —
    // which is what keeps a dimmed icon dim instead of grey-on-grey.
    readonly property string source: {
        const text = view.text();
        if (!text)
            return "";

        const out = text
            .replace(/#\{([^}]+)\}/g, () => root.stroke.toString())
            .replace(/currentColor/g, () => root.stroke.toString());

        return "data:image/svg+xml;utf8," + encodeURIComponent(out);
    }

    FileView {
        id: view

        path: Qt.resolvedUrl("../assets/icons/" + root.name + ".svg")

        // Blocking, unlike most reads in this tree: these are six files of a
        // few hundred bytes each on the same filesystem as the QML, and a lock
        // surface that paints an empty bar for a frame while they arrive is
        // worse than one that waits.
        blockLoading: true
    }

    Image {
        anchors.fill: parent

        source: root.source
        sourceSize.width: root.size
        sourceSize.height: root.size
    }
}
