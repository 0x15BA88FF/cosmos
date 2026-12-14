import QtQuick
import QtQuick.Layouts

import "../../config"

// One-line card content for state alerts (a toggle's on and off states share
// one alert). The card reads the live state, so pushing the same alert again
// updates this content in place instead of stacking the other state. The
// detail line takes the remaining width and right-aligns, keeping the halves
// on opposite edges of the shared alert width
RowLayout {
    id: root

    // Live state the card reflects
    property bool active: false

    property string icon: ""
    property string activeIcon: ""
    property string inactiveIcon: ""

    property string title: ""
    property string activeDetail: ""
    property string inactiveDetail: ""

    property color activeColor: Config.greenColor
    property color inactiveColor: Config.foregroundColor

    spacing: 8

    readonly property string shownIcon: root.active
        ? (root.activeIcon !== "" ? root.activeIcon : root.icon)
        : (root.inactiveIcon !== "" ? root.inactiveIcon : root.icon)

    // The disc is dimmed as a whole while inactive rather than only its
    // glyph, so the tint fades with the thing it is tinting and an off state
    // reads as one quiet shape instead of a pale glyph in a bright circle
    AlertIcon {
        name: root.shownIcon
        color: root.active ? root.activeColor : root.inactiveColor
        opacity: root.active ? 1 : 0.45
    }

    Text {
        text: root.title
        color: Config.foregroundColor
        font { bold: true; pixelSize: 13 }
        Layout.alignment: Qt.AlignVCenter
    }

    Text {
        text: root.active ? root.activeDetail : root.inactiveDetail
        color: Config.foregroundColor
        opacity: 0.45
        font.pixelSize: 13
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        Layout.fillWidth: true
    }
}
