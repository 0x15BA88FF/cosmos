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

    readonly property string source: {
        const text = view.text();
        if (!text)
            return "";

        const out = text
            .replace(/#\{([^}]+)\}/g, () => root.color.toString())
            .replace(/currentColor/g, () => root.color.toString());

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
    }
}
