// The segment Repeater's delegate reads `root` and the services from this file.
// Bound makes that capture explicit and checked at compile time rather than
// resolved through the creation context at runtime, which is the mechanism
// behind the standing delegate warnings elsewhere (DI-021). The segment
// declares its `index` and its `modelData` required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre's tab rail: one segment per page, and **the one you are on
// says its name**.
//
// This replaces a row of five-pixel dots, and the difference is the whole point
// of the panel's new shape. The grid under those dots paged because fourteen
// tiles did not fit, so a dot only ever had to say "first of two" — the pages
// were interchangeable and the position was all there was to report. The pages
// are *categories* now, so the indicator has to be able to name one, and a name
// is also something you can aim at: the rail is the readout and the control at
// the same time, where a dot that size could only be the former (and the clock
// panel's dots, which *are* clickable, are aimed at a set of five views whose
// names you learn once — a different trade on the same axis).
//
// **Every segment carries its word**, which it did not used to: only the
// selected one was named and the other two were bare glyphs, on the grounds
// that three icons with three labels came to about 210px of header. They do
// fit, at 10px rather than 11 and with the gaps tightened — see
// `controlTabLabelSize` — and the header was measured with the power button's
// own new label in it, which is the tighter constraint.
//
// What the old shape cost: a tab rail where two of the three segments are
// unnamed can only be read by the page you are already on. "What is on the
// other two" was a question you answered by clicking, which is the one thing a
// rail along the top of a panel exists to prevent.
//
// The capsule still eases between its lit and unlit colours as the selection
// moves, but no longer between widths — every segment is now the width of its
// own word, so there is nothing to animate and nothing that moves its
// neighbours when the page changes.
//
// It renders ControlService's page list and owns nothing: the names, the order
// and which one is up are all there, because a view can be unloaded and a
// session must not be (DI-016).
Item {
    id: root

    // The glyph and the word for each page, keyed by the name ControlService
    // publishes. Here rather than in the service for the reason every other
    // view/service split in the island is drawn that way round: the service
    // says *what the pages are*, this says what they look like, and a glyph
    // name is not session state.
    //
    // The order comes from `ControlService.pages`, not from this — so a page
    // added there and not described here draws an empty capsule, which is a
    // loud failure rather than a silent reordering.
    readonly property var labels: ({
        "connect": { icon: "net", name: "Connect" },
        "system": { icon: "gauge", name: "System" },
        "tools": { icon: "bolt", name: "Tools" }
    })

    implicitWidth: rail.implicitWidth
    implicitHeight: Config.controlHeaderButtonSize

    width: root.implicitWidth
    height: root.implicitHeight

    Row {
        id: rail

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        spacing: Config.controlTabGap

        Repeater {
            model: ControlService.pages

            Item {
                id: tab

                required property int index
                required property string modelData

                readonly property var describe: root.labels[tab.modelData] ?? null
                readonly property bool current: tab.index === ControlService.page

                // The corner this segment actually wears, so the keyboard ring
                // traces the capsule instead of guessing one from the item's
                // proportions (see IslandModule.selectionRing)
                readonly property real keyboardRadius: Config.controlHeaderButtonSize / 2

                // Always a capsule with room for the word. Fixed per segment
                // rather than animated: the width no longer depends on which
                // page is up, so there is nothing to ease between — and a Row
                // whose children all hold still is one less thing moving when
                // the page changes.
                width: Config.controlHeaderButtonSize
                    + Config.controlTabLabelGap + name.implicitWidth
                    + Config.controlTabLabelPad

                height: Config.controlHeaderButtonSize

                Rectangle {
                    anchors.fill: parent

                    radius: height / 2

                    // Lit for the page you are on, a dim tint for the two you
                    // are not — the same 0.15/0.25 ground the panel's other
                    // buttons use, with the selected one taking the foreground
                    // outright. A segment that was merely *brighter* than its
                    // neighbours would be competing with the hover step for the
                    // same signal.
                    color: tab.current ? Config.foregroundColor
                        : area.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.25)
                            : Qt.alpha(Config.foregroundColor, 0.12)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                // Pinned to the leading end rather than centred, so it does not
                // drift sideways while the capsule grows around it
                Icon {
                    id: glyph

                    anchors.left: parent.left
                    anchors.leftMargin: (Config.controlHeaderButtonSize
                        - Config.controlHeaderGlyphSize) / 2
                    anchors.verticalCenter: parent.verticalCenter

                    name: tab.describe !== null ? tab.describe.icon : "circle"
                    size: Config.controlHeaderGlyphSize

                    // Inverted on the lit capsule, the same way an active
                    // tile's glyph is
                    color: tab.current ? Config.backgroundColor : Config.foregroundColor

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                // The segment's name, on every segment. Its `implicitWidth` is
                // what the capsule above is sized from.
                //
                // The colour is the only thing left that separates the current
                // segment from the other two, so it carries the inversion the
                // capsule does: dark on the lit one, foreground on the unlit
                // ones. Both animate, because the page can change without this
                // being clicked — a keybind, or the pager settling — and a
                // word that snapped while its capsule faded would read as two
                // separate things happening.
                Text {
                    id: name

                    anchors.left: glyph.right
                    anchors.leftMargin: Config.controlTabLabelGap
                    anchors.verticalCenter: parent.verticalCenter

                    text: tab.describe !== null ? tab.describe.name : ""
                    font.pixelSize: Config.controlTabLabelSize
                    font.bold: true
                    color: tab.current ? Config.backgroundColor : Config.foregroundColor
                    // The unlit segments sit back a step rather than matching
                    // the lit one's weight: three equally loud words would make
                    // the rail a row of three buttons again, with nothing
                    // saying which page you are on.
                    opacity: tab.current ? 1 : 0.7

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                MouseArea {
                    id: area

                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    // Takes no argument: the keyboard ring activates a
                    // MouseArea target by calling clicked(null), and a segment
                    // does the same thing whichever input reached it
                    onClicked: {
                        IslandService.interact();
                        ControlService.setPage(tab.index);
                    }
                }
            }
        }
    }
}
