// The row delegate reads ids from this file — `root`, `body`. Bound makes
// those captures explicit and checkable instead of resolved through the
// creation context at runtime, which is the mechanism behind the standing
// delegate warnings in the notification views (DI-021). Same reasoning, and
// the same requirement (`required property` on every model property), as
// MenuView and LauncherView.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The device list that expands *underneath* a slider in the control centre.
//
// It is not a popup. It is part of the panel's own vertical stack, so opening
// it pushes everything below it down and the island's height follows — which
// is why this collapses to a height of 0 rather than positioning itself over
// anything. A floating popup would need its own window and would have to win
// keyboard and pointer focus away from the island and give both back, which
// is the problem WlrKeyboardFocus already makes hard enough once (DI-011).
//
// The list is live: `devices` is bound to AudioDevicesService, which rebuilds
// on every pipewire node change, so a headset connecting or an HDMI cable
// going in updates the rows while the list is open.
Item {
    id: root

    // The nodes to list, and which one is currently the default
    property var devices: []
    property var current: null

    // Whether the list is expanded. It collapses to nothing rather than being
    // unloaded, so opening and closing are one animated height and not two
    // lifecycles.
    property bool open: false

    // Called with the chosen node. The caller sets the default — this view
    // renders the list and reports the pick, it does not own the preference.
    signal picked(var node)

    readonly property int count: root.devices.length

    // Rows shown at once. Past the cap the list scrolls rather than growing
    // the panel — see Config.controlMenuMaxRows for why it is capped at all.
    readonly property int visibleRows:
        Math.min(root.count, Config.controlMenuMaxRows)

    // At least one row's worth even with nothing to list, so the empty state
    // below has somewhere to draw
    readonly property int drawnRows: Math.max(1, root.visibleRows)

    readonly property real rowsHeight: root.drawnRows * Config.controlMenuRowHeight
        + (root.drawnRows - 1) * Config.controlMenuRowSpacing

    // The room this list takes when open, gap included. The gap belongs to the
    // list rather than to the stack above it, so the panel's spacing between
    // *sliders* stays uniform whether or not a list is out.
    readonly property real openHeight: Config.controlMenuGap + root.rowsHeight

    // The height this list is heading for: a step function of `open`, which is
    // what the panel measures to size itself (see ControlView's note on
    // implicitHeight). `height` below eases to it; this does not — so the
    // panel's layout input is never a function of an animated value (DI-004),
    // and the implicit size stays a stable input rather than being animated
    // (DI-020).
    readonly property real targetHeight: root.open ? root.openHeight : 0

    implicitHeight: root.targetHeight

    height: root.targetHeight
    clip: true

    // Leaves the scene once collapsed. `height: 0` is not enough to take a
    // subtree out of the input path, and neither is `enabled: false` (agent
    // guide §6 pitfalls 1 and 2) — a zero-height clipped list still has
    // interactive rows inside it, and the keyboard ring walks on `visible`
    // alone, so a collapsed list would otherwise stay in the ring.
    visible: root.height > 0.5

    // The same duration and easing as the pill's own `Behavior on height`,
    // started by the same state change, so the two run in lockstep: the
    // content below this list pushes down at exactly the rate the island
    // grows. One apparent motion, nothing clipped at the bottom edge on the
    // way, and no second animation chasing the first.
    Behavior on height {
        NumberAnimation {
            duration: Config.animationDuration
            easing.type: Config.easingStandard
        }
    }

    // First row of the window into a longer list. Clamped in one place so the
    // two ways it moves — the wheel, and the list getting shorter underneath
    // it — cannot disagree.
    property int offset: 0

    readonly property int maxOffset:
        Math.max(0, root.count - Config.controlMenuMaxRows)

    onCountChanged: root.offset = Math.min(root.offset, root.maxOffset)

    // A list reopened later starts at the top rather than wherever it was
    // scrolled to the last time, which would be a position the user cannot see
    // the reason for
    onOpenChanged: if (!root.open) root.offset = 0

    // Returns whether the window actually moved, which is what lets the
    // keyboard ring tell "scrolled" from "already at the end" and hand the
    // move on in the second case (see the row's `keyboardScroll`).
    function scrollBy(rows: int): bool {
        const next = Math.max(0, Math.min(root.maxOffset, root.offset + rows));
        if (next === root.offset)
            return false;

        root.offset = next;
        return true;
    }

    // Only the rows on screen exist, which is also what keeps the keyboard
    // ring walking exactly what the user can see — the same reasoning as the
    // icon menu's row window.
    readonly property var rows: root.devices.slice(
        root.offset, root.offset + Config.controlMenuMaxRows)

    // The rows sit at the *bottom*, below the gap, so while this item grows
    // they slide down out of the slider above instead of being revealed from a
    // fixed top edge. Opening then reads as the list coming out from under the
    // control it belongs to, which is what it is.
    Item {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        height: root.rowsHeight

        // Consumes the wheel so a scroll over the list scrolls the list and —
        // just as importantly — does not reach the island's own handler below
        // the pill, which reads anything it is left as a view cycle (DI-036).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton

            // It carries `clicked` like any MouseArea, so without this it
            // would be collected as a keyboard target covering the whole list
            // (see IslandModule.collectKeyboardItems) — the icon menu's wheel
            // catcher and the media card's seek track opt out the same way
            property bool keyboardSkip: true

            // One row per notch, or per `scrollStepPixels` of touchpad travel.
            // Acting once per wheel *event* is right for a wheel and useless
            // on a touchpad, where one swipe is dozens of small pixel deltas
            // and so ran the whole list in a single gesture.
            onWheel: wheel => stepper.take(wheel)

            WheelStepper {
                id: stepper

                onStepped: direction => {
                    IslandService.interact();
                    root.scrollBy(direction);
                }
            }
        }

        Column {
            anchors.fill: parent

            spacing: Config.controlMenuRowSpacing

            Repeater {
                model: root.rows

                Rectangle {
                    id: row

                    required property var modelData
                    required property int index

                    readonly property bool isCurrent: row.modelData === root.current

                    width: body.width
                    height: Config.controlMenuRowHeight

                    radius: Config.controlMenuRowRadius
                    // Hover is a brightness step, like the launcher's and the
                    // icon menu's rows: a monochrome list stays a list
                    color: area.containsMouse
                        ? Qt.alpha(Config.foregroundColor, 0.09) : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }

                    // The device's glyph in a circle, like the tiles' icons
                    // above, so a row reads as belonging to the same panel
                    Rectangle {
                        id: badge

                        anchors.left: parent.left
                        anchors.leftMargin: Config.controlMenuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlMenuIconSize
                        height: Config.controlMenuIconSize
                        radius: width / 2
                        color: Qt.alpha(Config.foregroundColor, 0.12)

                        Icon {
                            anchors.centerIn: parent

                            // Always resolves to something —
                            // AudioDevicesService falls back to a plain
                            // speaker or microphone — so unlike the icon
                            // menu's optional glyphs this needs no Loader to
                            // keep an empty `name` out of the SVG path
                            name: AudioDevicesService.deviceIcon(row.modelData)
                            size: Config.controlMenuGlyphSize
                            color: Config.foregroundColor
                        }
                    }

                    Text {
                        anchors.left: badge.right
                        anchors.leftMargin: Config.controlMenuRowGap
                        anchors.right: tick.left
                        anchors.rightMargin: Config.controlMenuRowGap
                        anchors.verticalCenter: parent.verticalCenter

                        text: AudioDevicesService.deviceName(row.modelData)
                        font.pixelSize: 12
                        color: Config.foregroundColor
                        // The current device is the one worth finding at a
                        // glance, so the others step back rather than it
                        // stepping forward: a list where one row is brighter
                        // reads better than one where every other row is
                        // dimmer than normal
                        opacity: row.isCurrent ? 1 : 0.7
                        elide: Text.ElideRight
                    }

                    // The tick on the current default. It keeps its width
                    // whether or not it is showing, so the name column is the
                    // same width on every row and the text does not shift as
                    // the default moves between them.
                    Item {
                        id: tick

                        anchors.right: parent.right
                        anchors.rightMargin: Config.controlMenuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlMenuGlyphSize
                        height: Config.controlMenuGlyphSize

                        Icon {
                            anchors.centerIn: parent

                            name: "check"
                            size: Config.controlMenuGlyphSize
                            color: Config.foregroundColor
                            opacity: row.isCurrent ? 1 : 0

                            // Fades rather than appearing, so picking a device
                            // reads as the tick moving between two rows —
                            // which is what the pick delay exists to let the
                            // user see (see ControlService.pickDelay)
                            Behavior on opacity {
                                NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
                            }
                        }
                    }

                    MouseArea {
                        id: area

                        anchors.fill: parent

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton

                        // The corner this row's background actually wears, so
                        // the keyboard ring traces the row instead of guessing
                        // a capsule from its proportions (see
                        // IslandModule.selectionRing)
                        property real keyboardRadius: Config.controlMenuRowRadius

                        // Walking the ring off the end of the window scrolls
                        // the window by one instead of handing the move on.
                        //
                        // Only the rows on screen exist as items, so without
                        // this the keyboard could not reach a seventh device at
                        // all — the ring had nothing to walk onto and wrapped
                        // around to the top of the panel instead. A row that
                        // is not at an edge, or a window already at its end,
                        // declines and the ring moves normally (which at the
                        // bottom of the list is on to the next slider, exactly
                        // as it should be). See IslandModule.scrollSelection.
                        function keyboardScroll(direction) {
                            if (direction > 0 && row.index === root.rows.length - 1)
                                return root.scrollBy(1);
                            if (direction < 0 && row.index === 0)
                                return root.scrollBy(-1);

                            return false;
                        }

                        // Takes no argument: the ring activates a MouseArea
                        // target by calling clicked(null), and the row does
                        // the same thing whichever input reached it
                        onClicked: root.picked(row.modelData)
                    }
                }
            }
        }

        // A list with nothing in it. One row's worth, so the surface still
        // looks like a list rather than collapsing to nothing and leaving the
        // right click looking like it failed.
        //
        // Unlike a tray menu this is never a list that has not arrived yet —
        // pipewire's node set is already populated by the time the island can
        // be opened — so it says what is true straight away rather than
        // waiting out a settle the way MenuView has to.
        Item {
            anchors.fill: parent

            visible: root.count === 0

            Row {
                anchors.centerIn: parent
                spacing: Config.controlMenuRowGap

                // Opaque colour dimmed through opacity: Icon substitutes
                // `color.toString()` into the SVG, and a colour carrying alpha
                // stringifies as #AARRGGBB, which is not the byte order SVG
                // reads. Same note as the icon menu's row icons.
                Icon {
                    anchors.verticalCenter: parent.verticalCenter

                    name: "unplug"
                    size: Config.controlMenuGlyphSize
                    color: Config.foregroundColor
                    opacity: 0.4
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter

                    text: "No devices"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.45)
                }
            }
        }
    }
}
