// The row delegate reads ids from this file — `root`, `list`. Bound makes those
// captures explicit and checkable instead of resolved through the creation
// context at runtime, which is the mechanism behind the standing delegate
// warnings in the notification views (DI-021). Every model property it reads is
// declared `required`.
pragma ComponentBehavior: Bound

import Quickshell.Bluetooth
import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The Bluetooth picker: the control centre's second level behind the Bluetooth
// tile's chevron.
//
// The same shape as the Wi-Fi picker beside it — a header, a window of five
// rows, one gesture on the body and one destructive one behind a right click —
// and that is deliberate: they are the two halves of one question ("what is this
// machine talking to"), and a device list that looked different from a network
// list would be two vocabularies in one panel. What differs is only what a row
// *is*:
//
//  - **Three states, one gesture.** A connected device disconnects, a known one
//    connects, an unknown one pairs. BluetoothService.activate picks; the row
//    does not know which case it is in.
//  - **Discovery is the scan**, and like the Wi-Fi scan it runs only while this
//    surface is open — it holds the radio in a duty cycle that costs power and
//    interferes with a connected headset's audio.
//  - **The battery is in the status line**, because it is the one fact about a
//    connected peripheral worth reading at a glance and BlueZ only reports it
//    while the device is up.
//
// **Pairing here is the "just works" kind.** A device that wants a passkey typed
// in or a comparison confirmed needs a BlueZ *pairing agent*, which Quickshell's
// binding does not publish — see BluetoothService.activate. Headsets, speakers,
// mice and phones pair from here; a keyboard asking for a code will not, and the
// row says "Pairing failed" rather than spinning forever.
//
// It renders service state and owns none of it: the devices are
// BluetoothService's, and the window offset is the only state this view holds.
Item {
    id: root

    // Whether this surface is the panel's current second level. Bound by
    // ControlView; it is what starts and stops discovery.
    property bool open: false

    onOpenChanged: {
        BluetoothService.setDiscovering(root.open);

        if (!root.open)
            root.offset = 0;
    }

    // Powering the adapter down while the picker is open has to stop discovery
    // too — BlueZ refuses the call on a disabled adapter, so a flag left true
    // would be a scan this surface believes is running and is not.
    readonly property bool enabled: BluetoothService.enabled

    onEnabledChanged: if (root.open) BluetoothService.setDiscovering(root.enabled)

    // ---- what is around ----------------------------------------------------

    readonly property var devices: BluetoothService.allDevices

    readonly property int count: root.devices.length

    // ---- the window --------------------------------------------------------
    //
    // Only the rows on screen exist, which is also what keeps the keyboard ring
    // walking exactly what the user can see — the same reasoning as the device
    // lists' and the icon menu's row windows. A discovery scan in a busy room
    // turns up a lot of rows.
    property int offset: 0

    readonly property int maxOffset:
        Math.max(0, root.count - Config.controlPickerMaxRows)

    onCountChanged: root.offset = Math.min(root.offset, root.maxOffset)

    readonly property var rows: root.devices.slice(
        root.offset, root.offset + Config.controlPickerMaxRows)

    function scrollBy(step: int): bool {
        const next = Math.max(0, Math.min(root.maxOffset, root.offset + step));
        if (next === root.offset)
            return false;

        root.offset = next;
        return true;
    }

    // ---- the surface's own height ------------------------------------------
    //
    // A step function of state: a header and the rows in the window. The pill
    // eases to it through its own Behavior (R-C2), so this must never be read
    // back off an animated child (DI-004).
    //
    // At least one row's worth with nothing found, so the empty state has
    // somewhere to draw and the surface does not collapse to a header.
    readonly property int drawnRows: Math.max(1, root.rows.length)

    readonly property real rowsHeight:
        root.drawnRows * Config.controlGroupRowHeight
        + (root.drawnRows - 1) * Config.controlGroupRowSpacing

    implicitWidth: Config.controlWidth
    implicitHeight: Config.controlPickerHeaderHeight
        + Config.controlPickerHeaderGap + root.rowsHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here. Discovery republishes the device
    // set as it goes, which *destroys* one set of row items and builds another —
    // and a ring target that is neither null nor alive draws a zero-size box
    // with a NaN radius.
    readonly property var ringContents: root.rows

    // ---- the header --------------------------------------------------------
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.controlPickerHeaderHeight

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            text: "Bluetooth"
            font.pixelSize: 12
            font.bold: true
            color: Config.foregroundColor
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            // What the radio is doing, which is the whole reason a picker has a
            // header: an empty list and a search in progress look identical
            // otherwise.
            text: {
                if (!BluetoothService.adapterPresent)
                    return "No adapter";
                if (!BluetoothService.enabled)
                    return "Radio off";
                if (BluetoothService.discovering)
                    return root.count === 0 ? "Scanning…"
                        : "Scanning · " + root.count;

                return root.count === 1 ? "1 device" : root.count + " devices";
            }

            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.5)
        }
    }

    // ---- the list ----------------------------------------------------------
    //
    // Arithmetic placement in a plain Item rather than a Column, for the reason
    // ControlTileGrid records: a positioner skips children that are not visible,
    // so the empty-state line would repack the rows around itself as it came and
    // went.
    Item {
        id: list

        anchors.top: header.bottom
        anchors.topMargin: Config.controlPickerHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // Consumes the wheel so a scroll over the list scrolls the list and does
        // not reach the island's own handler below the pill, which reads
        // anything it is left as a view cycle (DI-036).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton

            // It carries `clicked` like any MouseArea, so without this it would
            // be collected as one keyboard target covering the whole list.
            // `enabled: false` would not be enough: the ring walks on `visible`
            // (DI-008).
            property bool keyboardSkip: true

            onWheel: wheel => stepper.take(wheel)

            WheelStepper {
                id: stepper

                onStepped: direction => {
                    IslandService.interact();
                    root.scrollBy(direction);
                }
            }
        }

        Repeater {
            model: root.rows

            ControlPickerRow {
                id: row

                required property var modelData
                required property int index

                readonly property var device: row.modelData

                x: 0
                y: row.index * (Config.controlGroupRowHeight
                    + Config.controlGroupRowSpacing)
                width: list.width
                height: Config.controlGroupRowHeight

                glyph: BluetoothService.deviceIcon(row.device)
                label: BluetoothService.deviceLabel(row.device)
                status: BluetoothService.deviceStatus(row.device)
                active: row.device?.connected ?? false

                // Breathing while a handshake is in flight. `pairing` as well as
                // the two transitional states: pairing is the slowest thing in
                // here and the one most likely to fail, so a row that said
                // nothing while it ran would be the worst case.
                busy: (row.device?.pairing ?? false)
                    || row.device?.state === BluetoothDeviceState.Connecting
                    || row.device?.state === BluetoothDeviceState.Disconnecting

                // A blocked device cannot be connected to at all, and unblocking
                // is not something this panel offers — `bluetoothctl unblock` is.
                interactive: !(row.device?.blocked ?? false)

                // Only a device we have keys for has anything to forget.
                hasAction: (row.device?.paired ?? false) || (row.device?.bonded ?? false)
                actionIcon: "trash-2"

                onActivated: BluetoothService.activate(row.device)
                onAction: BluetoothService.forgetDevice(row.device)

                // Walking the ring off the end of the window scrolls it by one
                // instead of handing the move on — see
                // IslandModule.scrollSelection and the same function in the
                // Wi-Fi picker.
                function keyboardScroll(direction) {
                    if (direction > 0 && row.index === root.rows.length - 1)
                        return root.scrollBy(1);
                    if (direction < 0 && row.index === 0)
                        return root.scrollBy(-1);

                    return false;
                }

                Tooltip { content: deviceTip }

                Component {
                    id: deviceTip

                    TooltipRows {
                        title: BluetoothService.deviceLabel(row.device)
                        accent: row.device.connected
                            ? Config.foregroundColor
                            : Qt.alpha(Config.foregroundColor, 0.85)
                        minContentWidth: 150

                        rows: [
                            { k: "State", v: BluetoothService.deviceStatus(row.device) },
                            { k: "Address", v: String(row.device.address ?? "") },
                            { k: "Click", v: row.device.connected ? "Disconnect"
                                : (row.device.paired || row.device.bonded)
                                    ? "Connect" : "Pair" },
                            { k: "Right click", v: (row.device.paired || row.device.bonded)
                                ? "Forget this device" : "—" }
                        ]
                    }
                }
            }
        }

        // Nothing found. One row's worth, so the surface still looks like a list
        // rather than collapsing to a header and leaving the chevron looking
        // like it failed.
        Item {
            anchors.left: parent.left
            anchors.right: parent.right

            y: 0
            height: Config.controlGroupRowHeight
            visible: root.count === 0

            Row {
                anchors.centerIn: parent
                spacing: Config.controlGroupRowGap

                // Opaque colour dimmed through opacity: Icon substitutes
                // `color.toString()` into the SVG, and a colour carrying alpha
                // stringifies as #AARRGGBB, which is not the byte order SVG
                // reads.
                Icon {
                    anchors.verticalCenter: parent.verticalCenter

                    name: BluetoothService.enabled ? "bluetooth" : "bluetooth-off"
                    size: Config.controlGroupGlyphSize
                    color: Config.foregroundColor
                    opacity: 0.4
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter

                    text: !BluetoothService.adapterPresent ? "No Bluetooth adapter"
                        : !BluetoothService.enabled ? "Turn Bluetooth on to scan"
                        : "Looking for devices"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.45)
                }
            }
        }
    }
}
