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

    // ---- what the two gestures mean, for both kinds of icon -------------
    //
    // Left click does the thing; right click (and a long press, which is the
    // same gesture for a thumb) opens the menu behind it. One rule for the
    // pins and the tray, so pointing at an icon in this view and pressing the
    // right button always means "what else can this do?".
    //
    // It replaced a right click on a pin guessing at the entry's new-window
    // action and a right click on a tray item calling SecondaryActivate() —
    // two different gestures for the same button, neither of which told the
    // user what else was available.

    // Primary activation for a pinned app: launch it
    function activatePin(entry) {
        entry.execute();
    }

    // Primary activation for a tray item.
    //
    // Activate() is the item's own primary action, and that is what a left
    // click is — except for an item that declares it has none (`ItemIsMenu`,
    // which Quickshell surfaces as `onlyMenu`), where the menu *is* the
    // primary action and a click that did nothing would be the alternative.
    function activateTray(item) {
        if (item.onlyMenu && item.hasMenu) {
            IslandService.openTrayMenu(item);
            return;
        }

        item.activate();
    }

    // Secondary activation for a tray item: its own menu, which is where tray
    // applications put everything they can do — they commonly leave Activate()
    // as a bare window raise. An item with no menu falls back to the item's
    // SecondaryActivate(), which is its own second gesture and not ours to
    // redefine.
    function openTrayMenu(item) {
        if (item.hasMenu) {
            IslandService.openTrayMenu(item);
            return;
        }

        item.secondaryActivate();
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
                                root.activatePin(slot.modelData);
                            }
                            longFired = false;
                        }

                        // The app's menu: Open, plus whatever its desktop
                        // entry declares (New Window, New Private Window…).
                        // Shift+Enter from the keyboard ring is the same
                        // gesture.
                        onRightClicked: {
                            IslandService.interact();
                            IslandService.openAppMenu(slot.modelData);
                        }

                        onMiddleClicked: {
                            IslandService.interact();
                            root.activatePin(slot.modelData);
                        }

                        onLongClicked: {
                            IslandService.interact();
                            IslandService.openAppMenu(slot.modelData);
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

                        // Keyboard parity: Enter activates the item,
                        // Shift+Enter opens its menu, Ctrl+Enter activates
                        // too, and holding Enter does the same as a long
                        // press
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
                            root.openTrayMenu(traySlot.modelData);
                        }

                        onMiddleClicked: {
                            IslandService.interact();
                            traySlot.modelData.activate();
                        }

                        onLongClicked: {
                            IslandService.interact();
                            root.openTrayMenu(traySlot.modelData);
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
