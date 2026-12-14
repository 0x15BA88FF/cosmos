import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../common"

// An alert's leading glyph, in a disc tinted with its own colour — the same
// vocabulary the control centre's rows and tiles use for theirs, so a glyph
// here reads as the same kind of thing rather than floating bare on the
// card, and sits in a shape that echoes the card's own rounded corners
// instead of fighting them.
//
// Every alert in this directory draws exactly one glyph, 16px, as the first
// child of its card's RowLayout — so this is that shape and nothing else:
// a name and a colour are all a card ever supplies, and the disc is a fixed
// size rather than a property, because there has never been a second one to
// need it.
Item {
    id: root

    property string name: ""
    property color color: Config.foregroundColor

    readonly property int glyphSize: 16
    readonly property int diameter: 24

    Layout.preferredWidth: root.diameter
    Layout.preferredHeight: root.diameter
    Layout.alignment: Qt.AlignVCenter

    implicitWidth: root.diameter
    implicitHeight: root.diameter

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(root.color, 0.18)
    }

    Icon {
        anchors.centerIn: parent

        name: root.name
        size: root.glyphSize
        color: root.color
    }
}
