import QtQuick

import "../config"

// One row of a `BarMenu`: an icon, a label, and a hit area over both.
//
// Rows take the menu's width while the menu takes *its* width from their
// implicit widths. That is not a cycle — an implicit width here is measured off
// the icon and the label and never off the row's own width — and it is what
// makes every hover highlight the same width as every other.
Item {
    id: root

    property string icon: ""
    property string label: ""

    // Marks the row that is already the case: the live keyboard layout. Said
    // with weight and full opacity rather than with a tick, which would cost a
    // column of space in every row to mark one of them.
    property bool current: false

    signal triggered()

    implicitWidth: contents.implicitWidth + Theme.barMenuInset * 2
    implicitHeight: Theme.barMenuRowHeight

    width: implicitWidth
    height: implicitHeight

    Rectangle {
        anchors.fill: parent

        radius: Theme.barMenuRowRadius
        // The hover role, not a tint of the text colour: `accent` is what
        // shadcn hovers with and what the island hovers with.
        color: hit.containsMouse ? Theme.accent : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationInstant
                easing.type: Theme.easingStandard
            }
        }
    }

    Row {
        id: contents

        anchors.left: parent.left
        anchors.leftMargin: Theme.barMenuInset
        anchors.verticalCenter: parent.verticalCenter

        spacing: Theme.barGlyphGap

        // A Loader and not a `visible:`-gated Icon. Bindings evaluate whether
        // or not an item is visible, and Icon builds its path out of `name` —
        // so an iconless row would read `icons/.svg`, log a failed read, and
        // still reserve the glyph's width, which is what pushed the layout
        // labels off their left edge on the first run.
        //
        // Iconless is the normal case for one of the two menus: the input
        // sources are a set of one kind of thing, and the same glyph on every
        // row would be a column of the same mark repeated.
        Loader {
            anchors.verticalCenter: parent.verticalCenter

            active: root.icon !== ""

            // `visible` as well as `active`: a Row skips an invisible child
            // entirely, where an inactive Loader is still a zero-width item
            // that collects the Row.spacing beside it — seven pixels of
            // indent on rows that have no icon to indent for.
            visible: active

            sourceComponent: Component {
                // Left-aligned and not centred, unlike the pills in the bar: a
                // column of labels that each centre themselves has no edge for
                // the eye to run down, and the icons would stagger with the
                // word lengths.
                Icon {
                    name: root.icon
                    size: Theme.barIconSize
                    color: root.current || hit.containsMouse
                        ? Theme.foreground : Theme.mutedForeground
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: root.label
            font.pixelSize: Theme.barTextSize
            font.weight: root.current ? Font.DemiBold : Font.Normal
            color: root.current || hit.containsMouse ? Theme.foreground : Theme.mutedForeground
        }
    }

    MouseArea {
        id: hit

        anchors.fill: parent

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: root.triggered()
    }
}
