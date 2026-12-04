import QtQuick
import QtQuick.Layouts

import "../../config"

// The level OSD's card content, shared by the volume, mic, and backlight
// OSDs: an icon, a progress bar sized to a ceiling (fills are shares of it,
// so overdrive stays inside the pill), and a percentage. What level the bar
// tracks and when it pops is not this card's business — the OSD views feed
// it their inputs. The bar takes the remaining width and the percentage
// right-aligns, so the halves sit on opposite edges of the shared alert width
RowLayout {
    id: card

    property string iconName: ""

    // Purple normally, red while overdriving past 100% (and the muted
    // drain keeps the purple, since muting is not overdriving)
    property color accent: Config.purpleColor

    // The fill as a share of the ceiling, 0..1
    property real fill: 0

    property real percent: 0

    spacing: 10

    Icon {
        name: card.iconName
        size: 16
        color: card.accent
        Layout.alignment: Qt.AlignVCenter
    }

    // Track with a fill that eases to the new level so fast key repeats
    // read as one smooth motion rather than steps
    Rectangle {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter

        height: 6
        radius: 3
        color: Qt.rgba(1, 1, 1, 0.12)

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            width: parent.width * card.fill
            height: parent.height
            radius: parent.radius
            color: card.accent

            Behavior on width {
                NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }
        }
    }

    Text {
        text: Math.round(card.percent)
        color: Config.foregroundColor
        opacity: 0.8
        font.pixelSize: 13
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        Layout.preferredWidth: 30
    }
}
