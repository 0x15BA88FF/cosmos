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
// Three icons with three labels would be about 210px of a 276px header, so only
// the selected segment carries its word and the other two are bare glyphs. The
// capsule eases between widths as the selection moves, which reads as one object
// sliding along the rail rather than three buttons swapping styles.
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

                // A circle when it is not the one showing, and a capsule with
                // room for the word when it is. The width is what animates, and
                // the Row re-lays its children around it for free — one motion,
                // and nothing the panel's *height* is computed from moves
                // (which is what keeps this clear of DI-004).
                width: Config.controlHeaderButtonSize + (tab.current
                    ? Config.controlTabLabelGap + name.implicitWidth
                      + Config.controlTabLabelPad
                    : 0)

                height: Config.controlHeaderButtonSize

                Behavior on width {
                    NumberAnimation {
                        duration: Config.durationStandard
                        easing.type: Config.easingStandard
                    }
                }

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

                // Always in the scene and faded rather than hidden, because its
                // `implicitWidth` is what the capsule above is sized from: a
                // Text that is not visible still measures, but one that is
                // destroyed and rebuilt would hand the Behavior a width of zero
                // for a frame on the way in.
                Text {
                    id: name

                    anchors.left: glyph.right
                    anchors.leftMargin: Config.controlTabLabelGap
                    anchors.verticalCenter: parent.verticalCenter

                    text: tab.describe !== null ? tab.describe.name : ""
                    font.pixelSize: Config.controlTabLabelSize
                    font.bold: true
                    color: Config.backgroundColor
                    opacity: tab.current ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                // The segment's name, and nothing more than that.
                //
                // Only the unselected segments have one, and the condition is
                // the whole rule: a tooltip is for a control with no words on
                // it. The selected segment is a glyph *and* its name, so it
                // has nothing left to explain — the other two are bare glyphs,
                // which is exactly the case a tooltip exists for.
                //
                // A HoverHandler inside, so it coexists with the MouseArea
                // below: hover is single-winner for a MouseArea but not for a
                // handler, the same pairing the night light button uses.
                Tooltip {
                    text: tab.describe !== null ? tab.describe.name : ""
                    active: !tab.current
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
