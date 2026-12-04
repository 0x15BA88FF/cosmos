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

    // Secondary activation for a pinned app: prefer a desktop entry's
    // new-window action, otherwise launch it normally. Used by right click
    // and long press so keyboard activation matches the pointer variants
    function openSecondary(entry) {
        const actions = entry.actions ?? [];
        for (let i = 0; i < actions.length; i++) {
            const action = actions[i];
            const id = String(action.id ?? "");
            const name = String(action.name ?? "");
            if (/new[-_ ]?window/i.test(id) || /new window/i.test(name)) {
                action.execute();
                return;
            }
        }
        entry.execute();
    }

    // Primary activation for a tray item: its own menu when it publishes one,
    // and plain activation when it does not.
    //
    // This is the right way round for a StatusNotifierItem, even though it is
    // the other way round from a desktop panel. Nearly every tray application
    // puts what it can actually do in the menu and leaves Activate() as a bare
    // window raise — some implement it as nothing at all, and the spec lets
    // them (`ItemIsMenu`, which Quickshell surfaces as `onlyMenu`). A row of
    // icons whose clicks mostly did nothing is what this replaces.
    //
    // Activation is still reachable on its own: middle click, or Ctrl+Enter
    // from the keyboard ring, always activates. Right click stays on
    // SecondaryActivate(), which is the item's own second gesture and not ours
    // to redefine.
    function activateTray(item) {
        if (item.hasMenu) {
            IslandService.openTrayMenu(item);
            return;
        }

        item.activate();
    }

    // Launcher button: circle with a bg holding the grid icon.
    //
    // Opens the omni launcher on its base view, where every mode is listed,
    // rather than dropping straight into the apps mode. Opens it in the island
    // this button is sitting in, rather than shelling out to `qs ipc -t
    // launcher` to raise a separate window as it used to. Pointer-first: the
    // click that got here is what the compositor granted focus for, so the
    // text field has the keyboard without the island having to take it
    IconButton {
        icon: "layout-grid-circles"

        onClicked: IslandService.openLauncher("", false)

        Tooltip { text: "Launcher" }
    }

    // Center group: pinned apps, or the system tray when the tray is open
    Item {
        id: center

        width: root.trayOpen ? trayRow.width : pinsRow.width
        height: root.size
        clip: true

        Behavior on width { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }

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
                    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

                    AppIcon {
                        entry: slot.modelData
                        anchors.fill: parent
                    }

                    MouseArea {
                        id: pinArea

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        signal rightClicked()
                        signal middleClicked()
                        signal longClicked()
                        property bool longClickEnabled: true
                        property bool longFired: false

                        onPressed: longFired = false
                        onCanceled: longFired = false

                        onPressAndHold: mouse => {
                            if (mouse.button === Qt.LeftButton) {
                                longFired = true;
                                pinArea.longClicked();
                            }
                        }

                        onClicked: mouse => {
                            const fromKeyboard = mouse === null;
                            const button = fromKeyboard ? Qt.LeftButton : mouse.button;

                            if (button === Qt.RightButton)
                                pinArea.rightClicked();
                            else if (button === Qt.MiddleButton)
                                pinArea.middleClicked();
                            else if (fromKeyboard || !longFired) {
                                IslandService.interact();
                                slot.modelData.execute();
                            }
                            longFired = false;
                        }

                        onRightClicked: {
                            IslandService.interact();
                            root.openSecondary(slot.modelData);
                        }

                        onMiddleClicked: {
                            IslandService.interact();
                            slot.modelData.execute();
                        }

                        onLongClicked: {
                            IslandService.interact();
                            root.openSecondary(slot.modelData);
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
                    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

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
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        // Keyboard parity: Enter does what a left click does
                        // (the item's menu, see root.activateTray),
                        // Ctrl+Enter activates, Shift+Enter is the item's
                        // secondary activation, and holding Enter does the
                        // same as a long press
                        signal rightClicked()
                        signal middleClicked()
                        signal longClicked()
                        property bool longClickEnabled: true
                        property bool longFired: false

                        onPressed: longFired = false
                        onCanceled: longFired = false

                        onPressAndHold: mouse => {
                            if (mouse.button === Qt.LeftButton) {
                                longFired = true;
                                traySlotArea.longClicked();
                            }
                        }

                        onClicked: mouse => {
                            const fromKeyboard = mouse === null;
                            const button = fromKeyboard ? Qt.LeftButton : mouse.button;

                            if (button === Qt.RightButton)
                                traySlotArea.rightClicked();
                            else if (button === Qt.MiddleButton)
                                traySlotArea.middleClicked();
                            else if (fromKeyboard || !longFired) {
                                IslandService.interact();
                                root.activateTray(traySlot.modelData);
                            }
                            longFired = false;
                        }

                        onRightClicked: {
                            IslandService.interact();
                            traySlot.modelData.secondaryActivate();
                        }

                        onMiddleClicked: {
                            IslandService.interact();
                            traySlot.modelData.activate();
                        }

                        onLongClicked: {
                            IslandService.interact();
                            traySlot.modelData.secondaryActivate();
                        }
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
