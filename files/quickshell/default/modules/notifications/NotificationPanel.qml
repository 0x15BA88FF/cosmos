import QtQuick
import QtQuick.Layouts

import "../common"
import "../../config"
import "../../services"

// The notification centre the island pill morphs into. The pill supplies the
// background and rounded outline; this item only lays out the header and the
// scrolling groups. Its height is fixed so expanding a group never changes
// the pill size.
Item {
    id: root

    implicitWidth: Config.notificationPanelWidth
    implicitHeight: Config.notificationPanelHeight

    readonly property int padding: Config.notificationPadding
    readonly property int headerHeight: 30
    readonly property int contentGap: 10

    property var expandedKeys: ({})

    function toggleGroup(key) {
        const next = Object.assign({}, root.expandedKeys);
        next[key] = !next[key];
        root.expandedKeys = next;
    }

    // ---- what the keyboard can reach --------------------------------------
    //
    // The island's ring walks this panel while the centre is up (see
    // IslandModule.activeViewRoot), and most of it needs nothing said here: the
    // header's two controls, each group's chevron, and every card's body, x and
    // action buttons are targets by the ordinary rule, because they all declare
    // `clicked`. Collection order is visual order in a single column, which is
    // why the centre asks for no `keyboardSpatial` — Tab, Up/Down and
    // Left/Right all step down it and mean the same thing.
    //
    // What a static surface does not need and this one does is below: the list
    // is rebuilt under the ring, and it scrolls under it.

    // What the ring will find in here, as one value that changes whenever the
    // set does. The cards are a Repeater over a plain JS array rebuilt on every
    // change to the tracked set, so an arrival or a dismissal *destroys* the
    // items the ring is holding references to; expanding a group swaps its
    // collapsed card for its whole list. IslandModule watches this and
    // re-walks, the same way it watches MenuView's rows — a ring target that is
    // neither null nor alive draws a zero-size box with a NaN radius.
    readonly property var ringContents:
        [NotificationService.groups, root.expandedKeys]

    // Where the list stands. The ring re-maps to its target off this, because
    // mapToItem() is not reactive and the *pointer* can scroll this list under
    // a keyboard selection: the pill's own wheel handler steps aside for the
    // centre, so a wheel over it reaches this Flickable (see IslandModule's
    // onWheel).
    readonly property real scrollY: flick.contentY

    // A revealed target lands this far clear of the window's edge rather than
    // flush against it, where the half-covered card beyond it reads as the list
    // ending there
    readonly property int revealMargin: 8

    // Whether an item belongs to the scrolling list rather than to the header,
    // which rides above the Flickable and never moves
    function inList(item) {
        for (let at = item; at !== null; at = at.parent) {
            if (at === listColumn)
                return true;
        }

        return false;
    }

    // Bring a ring target into view. The centre is the surface the ring's
    // `keyboardReveal` contract was left open for: it scrolls under its own
    // ring, so walking onto a card below the fold has to scroll to it —
    // otherwise the selection sits where the user cannot see it while Enter
    // still activates it. The island calls this on every move it makes.
    function keyboardReveal(item) {
        if (!item || !root.inList(item))
            return;

        const top = item.mapToItem(listColumn, 0, 0).y;
        const bottom = top + item.height;
        const furthest = Math.max(0, flick.contentHeight - flick.height);

        // A card with a preview can be taller than the window, and then no
        // scroll position shows all of it: show its top, which is where its
        // summary and its buttons are.
        if (item.height >= flick.height
                || top - root.revealMargin < flick.contentY)
            flick.contentY = Math.max(0,
                Math.min(furthest, top - root.revealMargin));
        else if (bottom + root.revealMargin > flick.contentY + flick.height)
            flick.contentY = Math.max(0,
                Math.min(furthest, bottom + root.revealMargin - flick.height));
    }

    // Whether the ring's target has scrolled out of the window. The island asks
    // before drawing the ring at all, because the ring is a child of the pill
    // rather than of this Flickable and so nothing clips it: a card the wheel
    // carried off under a keyboard selection would otherwise keep its outline
    // drawn across the header. The keyboard's own moves never reach this —
    // they reveal first — so this is the pointer's case alone.
    function keyboardOccluded(item) {
        if (!item || !root.inList(item))
            return false;

        const top = item.mapToItem(listColumn, 0, 0).y;
        const bottom = top + item.height;
        const windowTop = flick.contentY;
        const windowBottom = windowTop + flick.height;

        // A target taller than the window is never wholly inside it, so for
        // that one the question is only whether any of it is left
        if (item.height >= flick.height)
            return bottom <= windowTop || top >= windowBottom;

        return top < windowTop || bottom > windowBottom;
    }

    // No background gesture here on purpose. The panel's own background
    // briefly performed back on left click and close on right click; both
    // moved to the dim backdrop (see IslandDim), where they are outside the
    // pill and cannot be hit by a near-miss on a card. A click on this
    // background now falls through to the island's handler below the pill,
    // which only keeps the island alive.

    Connections {
        target: NotificationService

        function onPanelOpenChanged() {
            if (NotificationService.panelOpen)
                collapseReset.stop();
            else
                collapseReset.restart();
        }
    }

    // Groups are left open until the centre has finished closing, then reset.
    // Resetting on the instant the panel closes meant every open group played
    // its collapse animation on top of the pill's close morph — two motions
    // at once, and the one the eye follows is the wrong one. By the time this
    // fires the panel is off screen, so the groups snap back unseen and the
    // next open starts collapsed.
    Timer {
        id: collapseReset

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: {
            if (!NotificationService.panelOpen)
                root.expandedKeys = ({});
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: root.contentGap

        RowLayout {
            width: parent.width
            height: root.headerHeight
            spacing: 4

            Text {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 2
                text: "Notifications"
                color: Config.foregroundColor
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            // Fades and pops in rather than appearing. `visible` still
            // follows the opacity because these two live in a layout: an
            // invisible item gives its space back, so the row closes up once
            // the badge has gone instead of holding a gap for it.
            CountBadge {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 4
                visible: opacity > 0
                opacity: NotificationService.count > 0 ? 1 : 0
                scale: NotificationService.count > 0 ? 1 : 0.7
                count: NotificationService.count

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
                }

                Behavior on scale {
                    NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            ToggleButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 24
                implicitHeight: 24
                icon: NotificationService.dnd ? "bell-off" : "bell"
                iconSize: 13
                active: NotificationService.dnd
                activeColor: Config.amberColor
                onClicked: NotificationService.dnd = !NotificationService.dnd

                Tooltip {
                    text: NotificationService.dnd
                        ? "Do not disturb is on"
                        : "Silence new notifications"
                }
            }

            // Destructive, so it is tinted rather than bare — the same
            // treatment the DND toggle gets when it is on, in red instead of
            // amber. Setting hoverColor is what turns hover tracking on at
            // all (see IconButton).
            IconButton {
                Layout.alignment: Qt.AlignVCenter
                visible: opacity > 0
                opacity: NotificationService.clearableCount > 0 ? 1 : 0
                implicitWidth: 24
                implicitHeight: 24
                icon: "trash-2"
                iconSize: 13
                buttonColor: Qt.alpha(Config.dangerColor, 0.22)
                hoverColor: Qt.alpha(Config.dangerColor, 0.45)
                onClicked: NotificationService.clearAll()

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
                }

                Tooltip {
                    text: NotificationService.clearableCount === 1
                        ? "Clear 1 notification"
                        : "Clear %1 notifications".arg(
                            NotificationService.clearableCount)
                }
            }

        }

        Item {
            width: parent.width
            height: parent.height - root.headerHeight
                - 1 - root.contentGap * 2

            Flickable {
                id: flick

                anchors.fill: parent
                contentWidth: width
                contentHeight: listColumn.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: listColumn

                    width: flick.width
                    spacing: Config.notificationCardSpacing

                    Repeater {
                        model: NotificationService.groups

                        delegate: NotificationGroup {
                            width: listColumn.width
                            group: modelData
                            expanded: root.expandedKeys[group ? group.key : ""] === true

                            onToggleRequested:
                                root.toggleGroup(group ? group.key : "")
                        }
                    }
                }
            }

            // Fades rather than blinking out: expanding a group changes
            // whether the list overflows at all, and the bar appearing on the
            // same frame the group starts moving reads as a glitch beside it
            Rectangle {
                opacity: flick.contentHeight > flick.height ? 1 : 0
                width: 3
                height: Math.max(20,
                    flick.height * flick.height / flick.contentHeight)
                x: flick.width - width
                y: flick.contentY * (flick.height - height)
                    / Math.max(1, flick.contentHeight - flick.height)
                radius: width / 2
                color: Qt.alpha(Config.foregroundColor, 0.18)

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
                }
            }

            // Centred and out of the list's way, so this one can fade on
            // opacity alone — it fades up as the last card leaves instead of
            // appearing the instant the count hits zero
            ColumnLayout {
                anchors.centerIn: parent
                opacity: NotificationService.count === 0 ? 1 : 0
                spacing: 8

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
                }

                Icon {
                    Layout.alignment: Qt.AlignHCenter
                    name: "bell-off"
                    size: 26
                    color: Qt.alpha(Config.foregroundColor, 0.25)
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "You're all caught up"
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                    font.pixelSize: 12
                }
            }
        }
    }
}
