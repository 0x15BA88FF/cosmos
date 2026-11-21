import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Row {
    id: root

    readonly property int size: 24
    readonly property int groupGap: 10

    // Resolved pinned applications, from Config
    readonly property var entries: Config.pinnedApps

    readonly property bool trayOpen: IslandService.trayOpen

    spacing: root.groupGap

    // Launcher button: circle with a bg holding the grid icon
    IconButton {
        icon: "layout-grid-circles"

        onClicked: {
            IslandService.interact();
            Quickshell.execDetached(["qs", "ipc", "-t", "launcher"]);
        }

        Tooltip { text: "Launcher" }
    }

    // Center group: pinned apps, or the system tray when the tray is open
    Item {
        id: center

        width: root.trayOpen ? trayRow.width : pinsRow.width
        height: root.size
        clip: true

        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Row {
            id: pinsRow
            visible: !root.trayOpen
            spacing: 4

            Repeater {
                model: root.entries

                Item {
                    id: slot
                    required property var modelData

                    width: root.size
                    height: root.size

                    // Press feedback shrinks the icon
                    scale: pinArea.pressed ? 0.85 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    AppIcon {
                        entry: slot.modelData
                        anchors.fill: parent
                    }

                    MouseArea {
                        id: pinArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            IslandService.interact();
                            slot.modelData.execute();
                        }
                    }

                    Tooltip {
                        text: slot.modelData.name ?? ""
                    }
                }
            }
        }

        Row {
            id: trayRow
            visible: root.trayOpen
            spacing: 4

            Repeater {
                model: SystemTray.items

                Item {
                    id: traySlot
                    required property var modelData

                    width: root.size
                    height: root.size

                    // Press feedback shrinks the icon
                    scale: traySlotArea.pressed ? 0.85 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    IconImage {
                        source: traySlot.modelData.icon
                        anchors.fill: parent
                        anchors.margins: 1
                        asynchronous: true
                    }

                    MouseArea {
                        id: traySlotArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton
                        onClicked: traySlot.modelData.activate()
                    }

                    Tooltip {
                        // Prefer the item's own StatusNotifier tooltip when
                        // it provides one, falling back to the title
                        text: {
                            const item = traySlot.modelData;
                            if (item.tooltipTitle !== "")
                                return item.tooltipDescription !== ""
                                    && item.tooltipDescription !== item.tooltipTitle
                                    ? item.tooltipTitle + " · " + item.tooltipDescription
                                    : item.tooltipTitle;
                            return item.title !== "" ? item.title : item.id;
                        }
                    }
                }
            }
        }
    }

    // Tray toggle button: chevron flips pointing inward when closed, outward
    // when open, both sitting on the same circle bg as the launcher button
    IconButton {
        icon: "tray-chevron"
        iconRotation: root.trayOpen ? 180 : 0

        onClicked: {
            IslandService.interact();
            IslandService.trayOpen = !IslandService.trayOpen;
        }

        Tooltip { text: "System tray" }
    }
}
