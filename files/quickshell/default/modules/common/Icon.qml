import Quickshell.Io
import QtQuick

import "../../config"

Item {
    id: root

    property string name: ""

    property int size: 16

    property color color: Config.foregroundColor

    implicitWidth: size
    implicitHeight: size

    // The colour, with any alpha taken off it.
    //
    // `color.toString()` on a colour that has alpha gives "#AARRGGBB", and SVG
    // has no such notation: Qt's parser accepts 3, 6, 9 or 12 hex digits and
    // nothing else, so an eight-digit stroke is not a colour at all and the
    // shape falls back to black. On this island's dark surfaces that is an icon
    // that simply does not appear — which is how three call sites
    // (`Qt.alpha(Config.foregroundColor, …)` in the notification centre's empty
    // state, the media card's disc, the weather page's humidity and wind) came
    // to be drawing nothing at all. Measured through `islandDebug scene`: the
    // Icon was there, 12x12, visible, opacity 1, and invisible.
    //
    // So the alpha is split off here and composited by the Image below, where
    // Qt can actually do it. A caller writing `Qt.alpha(…)` now gets what it
    // plainly means.
    readonly property color solid:
        Qt.rgba(root.color.r, root.color.g, root.color.b, 1)

    readonly property string source: {
        const text = view.text();
        if (!text)
            return "";

        const out = text
            .replace(/#\{([^}]+)\}/g, () => root.solid.toString())
            .replace(/currentColor/g, () => root.solid.toString());

        return "data:image/svg+xml;utf8," + encodeURIComponent(out);
    }

    FileView {
        id: view

        path: Qt.resolvedUrl("../../assets/icons/" + root.name + ".svg")

        blockLoading: true
    }

    Image {
        anchors.fill: parent

        source: root.source
        sourceSize.width: root.size
        sourceSize.height: root.size

        // The alpha the SVG could not carry. On the Image rather than on the
        // Icon itself, so a caller that sets `opacity` on the Icon for its own
        // reasons (the media card fades its disc out) still multiplies with
        // this rather than fighting it.
        opacity: root.color.a
    }
}
