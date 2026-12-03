import QtQuick

import "../../config"

// A count in a circle. Used for the header's total and for a stacked group's
// member count.
//
// Always a circle, never a rounded rectangle: the size is driven off the
// label's own width but applied to **both** axes, so a longer number grows the
// circle rather than stretching it into a pill. That is the whole point of the
// component — the previous badge set `radius: height / 2` on a
// label-plus-padding width, which is a circle only while the label happens to
// be as wide as it is tall, and read as a rounded rectangle for anything past
// a single digit.
//
// Counts are clamped to `maxCount` and rendered as "99+" past it, so the
// circle has a known largest size instead of growing without limit.
Rectangle {
    id: root

    property int count: 0
    property int maxCount: 99

    // Smallest the circle goes. Sized so single *and* double digits both sit
    // inside it: the common cases are all one stable size, and the circle only
    // grows for the clamped "99+" label.
    property int minDiameter: 22

    property color badgeColor: Qt.alpha(Config.foregroundColor, 0.14)
    property color textColor: Qt.alpha(Config.foregroundColor, 0.85)

    readonly property string label: root.count > root.maxCount
        ? root.maxCount + "+" : String(root.count)

    readonly property int diameter: Math.max(
        root.minDiameter, Math.ceil(text.implicitWidth) + 8)

    implicitWidth: root.diameter
    implicitHeight: root.diameter
    width: root.implicitWidth
    height: root.implicitHeight
    radius: root.diameter / 2
    color: root.badgeColor

    Text {
        id: text

        anchors.centerIn: parent
        text: root.label
        color: root.textColor
        font.pixelSize: 10
        font.bold: true
    }
}
