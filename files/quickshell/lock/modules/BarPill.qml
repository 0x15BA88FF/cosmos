import QtQuick

import "../config"

// One capsule in the bottom bar: the account, the input source, the power
// button. The password field is the exception and keeps its own pill, because
// its fill follows focus rather than the pointer and it carries the refusal
// shake.
//
// Everything the three share lives here — the height, the capsule, the hairline
// border, and the rule about when the fill comes up — so that a bar of four
// pills reads as one row of one thing rather than as four controls that happen
// to be adjacent.
Item {
    id: root

    // Whatever goes inside, laid out in a centred row. Declared as the default
    // property so a caller writes the icon and the label as plain children.
    //
    // Which is why this component's *own* children are assigned through `data`
    // below instead of being written out as a body: overriding the default
    // property overrides it for this file too, so a Rectangle declared plainly
    // here would be parented into `contents` — and `contents` itself would be
    // parented into its own child list. An explicit `data` says which of the
    // two lists each object belongs to.
    default property alias content: contents.data

    // Whether this pill is a control at all. False makes it a readout: no
    // pointer cursor, no hover fill, no hit area — because a label that
    // highlights under the cursor is a label that promises something.
    //
    // The account pill is the readout, and it is the reason this property
    // exists: it is the same capsule as the two beside it and must not pretend
    // to be the same control.
    property bool interactive: false

    // Holds the fill up while the pill's own menu is open, so the control stays
    // lit under a menu the pointer has already left to reach a row of.
    property bool active: false

    property int inset: Theme.barInset

    readonly property bool hovered: hit.containsMouse

    signal clicked()

    implicitWidth: contents.implicitWidth + root.inset * 2
    implicitHeight: Theme.barHeight

    width: implicitWidth
    height: implicitHeight

    data: [
        Rectangle {
            anchors.fill: parent

            radius: height / 2

            // Always filled, and that is the correction. This used to be
            // transparent until hovered, on the reasoning that four filled
            // capsules over a wallpaper would read as a widget strip laid on
            // the photograph. What it actually read as was four outlines with
            // nothing inside them — and worse, the outline was white at 16%,
            // so how visible the bar was at all depended on which wallpaper
            // had come up. A control over an image has to bring its own
            // ground.
            color: root.interactive && (root.hovered || root.active)
                ? Theme.accent : Theme.card
            border.width: 1
            border.color: root.active ? Theme.ring : Theme.border

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durationQuick
                    easing.type: Theme.easingStandard
                }
            }

            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.durationQuick
                    easing.type: Theme.easingStandard
                }
            }
        },

        Row {
            id: contents

            anchors.centerIn: parent

            spacing: Theme.barGlyphGap
        },

        MouseArea {
            id: hit

            anchors.fill: parent

            // `visible` rather than `enabled`, so a readout pill is out of the
            // input path entirely and a click on it falls through to the
            // surface behind — which is the thing that dismisses an open menu.
            visible: root.interactive

            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: root.clicked()
        }
    ]
}
