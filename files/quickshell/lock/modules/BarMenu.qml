import QtQuick

import "../config"

// The list a bar pill opens: the input sources, the power actions.
//
// It drops *upward*. The bar is at the bottom edge of the screen, so a menu
// below its pill would be off the display — and the chevron in the bar points up
// for the same reason, which is the one thing on this screen that says where a
// list is about to appear before it does.
//
// Overflows its own bounds on purpose: nothing clips between here and the lock
// surface, so the menu is free to be taller than the bar it belongs to.
Rectangle {
    id: root

    property bool open: false

    // The rows, as plain children. Each one is a `BarMenuRow`.
    //
    // Assigned through `data` below for the same reason `BarPill` is: a default
    // property alias redirects this file's own children too, so the Column
    // would end up inside its own child list.
    default property alias rows: column.data

    // Never narrower than the pill it came out of. A menu a few pixels off its
    // control's width reads as misalignment rather than as two sizes, and the
    // caller is the only thing that knows how wide its own pill ended up.
    property real minWidth: 0

    // The widest row, measured off the rows' *implicit* widths and never off
    // their actual ones.
    //
    // `column.implicitWidth` is the obvious thing to use here and it is the
    // wrong one: a positioner's implicit size is the extent of its children's
    // `width`, and the rows take their width from this menu. That is a cycle
    // with a stable wrong answer — the menu settles at `minWidth` and clips
    // every label off. Measured: the power menu came up 34px wide, a column of
    // four icons with the words cut away.
    //
    // A row's implicit width is its icon and its label and nothing else, so
    // reading those breaks the loop. Reading them inside the binding is also
    // what subscribes to them, and `children` notifies when a Repeater adds or
    // drops a row.
    readonly property real contentWidth: {
        let widest = 0;
        for (let i = 0; i < column.children.length; i++)
            widest = Math.max(widest, column.children[i].implicitWidth);
        return widest;
    }

    // What a row should be wide. Rows are laid out by a Column, which stretches
    // nothing, so each one binds this — and that is also what makes every hover
    // highlight the same width as every other.
    readonly property real rowWidth: width - Theme.barMenuPadding * 2

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.top
    anchors.bottomMargin: Theme.barMenuGap

    width: Math.max(root.minWidth,
                    root.contentWidth + Theme.barMenuPadding * 2)

    // Animating the height and clipping is what makes it unroll rather than
    // appear. The rows are laid out at full size the whole time; the surface is
    // simply not showing all of them yet.
    // Height is safe to take from the Column: rows are given a fixed height and
    // never read the menu's, so there is no cycle on this axis.
    height: root.open
        ? column.implicitHeight + Theme.barMenuPadding * 2 : 0

    radius: Theme.barMenuRadius
    color: Theme.popover
    border.width: 1
    border.color: Theme.border

    clip: true
    opacity: root.open ? 1 : 0

    // Kept out of the input path while closed, so a collapsed menu cannot
    // swallow a click meant for the pill underneath it
    visible: opacity > 0

    Behavior on height {
        NumberAnimation {
            duration: Theme.durationSmooth
            easing.type: Theme.easingStandard
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.durationQuick
            easing.type: Theme.easingStandard
        }
    }

    data: [
        Column {
            id: column

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.barMenuPadding
        }
    ]
}
