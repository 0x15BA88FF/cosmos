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

            // Puts the centre down and nothing else. Deliberately not tinted
            // like the clear button beside it: that one throws notifications
            // away, this one only closes a surface, and two actions of such
            // different weight must not read as the same one.
            //
            // Where it goes is the whole point of it — see
            // NotificationService.dismissPanel(). The tooltip names which of
            // the two it will be, since "close" and "back" are different
            // promises and one button cannot look like both.
            IconButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 24
                implicitHeight: 24
                icon: "x"
                iconSize: 12
                buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                hoverColor: Qt.alpha(Config.foregroundColor, 0.2)
                onClicked: NotificationService.dismissPanel()

                Tooltip {
                    text: NotificationService.islandWasShown
                        ? "Back to the island"
                        : "Close notifications"
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Qt.alpha(Config.foregroundColor, 0.08)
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
