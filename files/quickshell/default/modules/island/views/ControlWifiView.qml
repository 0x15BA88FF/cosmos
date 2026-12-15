// The row delegate reads ids from this file — `root`, `list`. Bound makes those
// captures explicit and checkable instead of resolved through the creation
// context at runtime, which is the mechanism behind the standing delegate
// warnings in the notification views (DI-021). Every model property it reads is
// declared `required`.
pragma ComponentBehavior: Bound

import Quickshell.Networking
import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The Wi-Fi picker: the control centre's second level behind the Wi-Fi tile's
// chevron.
//
// What is in range, which one we are on, the passphrase a new one is asking
// for, and the two gestures that join and leave. It is the first thing in this
// panel that lists *the outside world* rather than this machine's settings, and
// three things follow from that:
//
//  - **It scans only while it is open.** A scan costs the radio airtime every
//    few seconds, so `NetworkService.scanning` is switched on by this surface
//    and off the moment it leaves. Nothing else in the panel has a running cost
//    to turn off.
//  - **It has a header, where a group deliberately has none.** A group opens
//    already explained by the tile that was pressed; a picker has to say that a
//    search is *running* and how many results it has, because an empty list and
//    a search in progress look identical otherwise.
//  - **The list is windowed, not grown.** Five rows, then it scrolls — the
//    island reserves its height once (DI-003), and how many access points are
//    in the air is not this shell's to decide.
//
// **Everything here is native.** `WifiNetwork` carries the strength, the
// security type, a `known` flag and `connect`/`connectWithPsk`/`disconnect`/
// `forget`, so no part of this is nmcli — see NetworkService's own note, which
// records what was measured about those values.
//
// It renders service state and owns none of it: what is in range is
// NetworkService's, which network is being authenticated is ControlService's,
// and the window offset is the only state this view holds — the same split
// ControlDeviceList has.
Item {
    id: root

    // Whether this surface is the panel's current second level. Bound by
    // ControlView; it is what starts and stops the scan.
    property bool open: false

    onOpenChanged: {
        NetworkService.scanning = root.open;

        if (!root.open) {
            root.offset = 0;
            ControlService.clearAuth();
        }
    }

    // The island counts this field as holding the keyboard
    // (IslandModule.keyboardActive reads it through ControlView), which it must:
    // reading only its own key handler, the island would conclude it had lost
    // the keyboard and start asserting Exclusive focus — which costs the
    // pointer client-wide. Exactly the launcher's problem, and the same answer.
    readonly property bool inputFocused: psk.activeFocus

    // ---- what is in range ---------------------------------------------------

    readonly property var networks: NetworkService.networks

    readonly property int count: root.networks.length

    // ---- the window ---------------------------------------------------------
    //
    // Only the rows on screen exist, which is also what keeps the keyboard ring
    // walking exactly what the user can see — the same reasoning as the device
    // lists' and the icon menu's row windows.
    property int offset: 0

    readonly property int maxOffset:
        Math.max(0, root.count - Config.controlPickerMaxRows)

    onCountChanged: root.offset = Math.min(root.offset, root.maxOffset)

    readonly property var rows: root.networks.slice(
        root.offset, root.offset + Config.controlPickerMaxRows)

    // Returns whether the window actually moved, which is what lets the keyboard
    // ring tell "scrolled" from "already at the end" and hand the move on in the
    // second case (see the row's `keyboardScroll`).
    function scrollBy(step: int): bool {
        const next = Math.max(0, Math.min(root.maxOffset, root.offset + step));
        if (next === root.offset)
            return false;

        root.offset = next;
        return true;
    }

    // ---- the passphrase a row is asking for ---------------------------------
    //
    // Which row, as an index into the window — and -1 when the field is not
    // showing at all, which covers both "nothing is being asked" and "the row
    // asking has been scrolled past". The field is drawn *under its row*, so a
    // row out of the window takes its field with it.
    //
    // The SSID is ControlService's, not this view's, and that is the point: the
    // list reorders itself as signal strengths move, so the delegate holding
    // "the field is open here" is destroyed and rebuilt under the user's fingers
    // (DI-016 — a view can be unloaded, a session must not be).
    readonly property string authSsid: ControlService.authSsid

    readonly property int authIndex: root.authSsid === "" ? -1
        : root.rows.findIndex(network => String(network.name ?? "") === root.authSsid)

    readonly property bool authShown: root.authIndex >= 0

    onAuthShownChanged: {
        if (root.authShown) {
            // Focused on arrival, which is the opposite of the clock panel's
            // task field — and right for the opposite reason. That one is
            // reached by scrolling, so grabbing the keyboard would swallow the
            // Up/Down that got you there; this one is opened *by clicking the
            // network you want*, so typing is the next thing that happens.
            psk.forceActiveFocus();
            return;
        }

        // A field that has left the window must not keep the keyboard, or
        // keystrokes would go somewhere the user cannot see.
        psk.text = "";
        psk.focus = false;
    }

    // ---- where everything sits ----------------------------------------------
    //
    // Arithmetic in a plain Item, *not* a Column — the same decision
    // ControlTileGrid records and for the same reason. A positioner skips
    // children that are not visible, so the empty-state line and the passphrase
    // field would repack the list around themselves as they came and went; and
    // the field has to be a *sibling* of the rows rather than a child of one,
    // because a scan republishes the network list every few seconds and
    // destroying a delegate destroys its children — which would take the
    // half-typed password and the keyboard focus with it.
    readonly property real rowStride:
        Config.controlGroupRowHeight + Config.controlGroupRowSpacing

    readonly property real authBlock:
        Config.controlPickerAuthGap + Config.controlPickerAuthHeight

    function rowY(index: int): real {
        return index * root.rowStride
            + (root.authShown && index > root.authIndex ? root.authBlock : 0);
    }

    readonly property real authY: root.authShown
        ? root.rowY(root.authIndex) + Config.controlGroupRowHeight
          + Config.controlPickerAuthGap
        : 0

    // ---- the surface's own height -------------------------------------------
    //
    // A step function of state: a header, the rows in the window, and the
    // passphrase field if one is open on a row that is showing. The pill eases
    // to it through its own Behavior (R-C2), so this must never be read back off
    // an animated child — see the note on ControlView.implicitHeight, which is
    // the same rule and the reason DI-004 exists.
    //
    // At least one row's worth even with nothing in range, so the empty state
    // has somewhere to draw and the surface does not collapse to a header.
    readonly property int drawnRows: Math.max(1, root.rows.length)

    readonly property real rowsHeight:
        root.drawnRows * Config.controlGroupRowHeight
        + (root.drawnRows - 1) * Config.controlGroupRowSpacing

    implicitWidth: Config.controlWidth
    implicitHeight: Config.controlPickerHeaderHeight + Config.controlPickerHeaderGap
        + root.rowsHeight + (root.authShown ? root.authBlock : 0)

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here. The rows are a Repeater over a
    // JS array, so a scan *destroys* one set of row items and builds another —
    // and a ring target that is neither null nor alive draws a zero-size box
    // with a NaN radius. IslandModule watches this the same way it watches
    // MenuView's rows.
    readonly property var ringContents: root.rows

    // ---- what each row says -------------------------------------------------
    //
    // One line, and it elides, so each case is the shortest true thing. The
    // glyph already carries the strength in three steps; the percentage is here
    // because three steps is not enough to tell two usable networks apart.

    function statusFor(network): string {
        if (!network)
            return "";

        const strength = Math.round(network.signalStrength * 100) + "%";

        if (network.stateChanging)
            return network.connected ? "Disconnecting…" : "Connecting…";

        if (network.connected)
            return "Connected · " + strength;

        // The reason the last attempt failed, on the row it failed on. Without
        // it a wrong passphrase is indistinguishable from a network that went
        // out of range: both leave the row disconnected with nothing said.
        if (NetworkService.failedSsid === String(network.name ?? ""))
            return NetworkService.failureText + " · " + strength;

        if (!NetworkService.canJoin(network))
            return "Enterprise · needs nmcli";

        const security = NetworkService.isSecured(network)
            ? WifiSecurityType.toString(network.security) : "Open";

        return (network.known ? "Saved · " : "") + security + " · " + strength;
    }

    // Always the full glyph. This used to swap between three icons of
    // shrinking weight — the full arc set, two arcs, one — and a row with the
    // lightest one sat in the list looking like it was drawn smaller and off
    // true from its neighbours, because it was: three glyphs with three
    // different amounts of ink in the same box read as three different sizes
    // even though every one of them fills the same bounds. Every row draws
    // the identical icon now, so every circle in the list weighs the same;
    // strength is read off `strengthColor` instead.
    function glyphFor(network): string {
        return "wifi";
    }

    // Three steps of strength, read as colour instead of as which arcs are
    // drawn — see glyphFor. Green for a network worth joining without a
    // second thought, amber for one that still works, and a plain dim tone
    // for a weak one: dim rather than a danger red, because a weak signal is
    // not a fault, merely a fact worth noticing at a glance.
    function strengthColor(network) {
        if (!network)
            return Config.foregroundColor;

        if (network.signalStrength >= 0.66)
            return Config.greenColor;
        if (network.signalStrength >= 0.33)
            return Config.amberColor;

        return Qt.alpha(Config.foregroundColor, 0.45);
    }

    // The gesture: join it, or leave it if we are on it.
    //
    // A secured network we have never seen opens the passphrase field instead,
    // which is the one case where the row's body does not complete the action —
    // and `needsPsk` is deliberately false for a *known* one, because
    // NetworkManager already holds that secret and asking again for a password
    // the system has is the thing a picker must not do.
    function activate(network): void {
        if (!network || !NetworkService.canJoin(network))
            return;

        if (network.connected) {
            NetworkService.disconnectNetwork(network);
            return;
        }

        if (NetworkService.needsPsk(network)) {
            ControlService.askAuth(String(network.name ?? ""));
            return;
        }

        NetworkService.connectNetwork(network);
    }

    function authNetwork(): var {
        for (const network of root.networks) {
            if (String(network.name ?? "") === root.authSsid)
                return network;
        }

        return null;
    }

    function submitPsk(): void {
        const network = root.authNetwork();
        if (network === null || psk.text === "")
            return;

        NetworkService.connectNetworkWithPsk(network, psk.text);

        psk.text = "";
        psk.focus = false;
        ControlService.clearAuth();
    }

    // ---- the header ---------------------------------------------------------
    //
    // The name on the left, what the radio is doing on the right. The right half
    // is the whole reason a picker has a header: "Scanning…" turning into "12 in
    // range" is the only feedback a radio search can give.
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.controlPickerHeaderHeight

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            text: "Wi-Fi"
            font.pixelSize: 12
            font.bold: true
            color: Config.foregroundColor
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            text: {
                if (!NetworkService.wifiEnabled)
                    return "Radio off";
                if (root.count === 0)
                    return "Scanning…";

                return root.count + " in range";
            }

            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.5)
        }
    }

    // ---- the list -----------------------------------------------------------
    Item {
        id: list

        anchors.top: header.bottom
        anchors.topMargin: Config.controlPickerHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // Consumes the wheel so a scroll over the list scrolls the list and —
        // just as importantly — does not reach the island's own handler below
        // the pill, which reads anything it is left as a view cycle (DI-036).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton

            // It carries `clicked` like any MouseArea, so without this it would
            // be collected as one keyboard target covering the whole list (see
            // IslandModule.collectKeyboardItems). `enabled: false` would not be
            // enough: the ring walks on `visible` (DI-008).
            property bool keyboardSkip: true

            // One row per notch, or per `scrollStepPixels` of touchpad travel.
            // Acting once per wheel *event* is right for a wheel and useless on
            // a touchpad, where one swipe is dozens of small pixel deltas.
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

                readonly property var network: row.modelData
                readonly property string ssid: String(row.network?.name ?? "")

                x: 0
                y: root.rowY(row.index)
                width: list.width
                height: Config.controlGroupRowHeight

                glyph: root.glyphFor(row.network)
                glyphColor: root.strengthColor(row.network)
                label: row.ssid
                status: root.statusFor(row.network)
                active: row.network?.connected ?? false
                busy: row.network?.stateChanging ?? false
                interactive: NetworkService.canJoin(row.network)

                // Only a saved network has anything to forget. The gesture is a
                // right click or Shift+Enter as well as the button — see the
                // note on ControlPickerRow.hasAction for why the keyboard needs
                // it to be both.
                hasAction: row.network?.known ?? false
                actionIcon: "unplug"

                onActivated: root.activate(row.network)
                onAction: {
                    if (root.authSsid === row.ssid)
                        ControlService.clearAuth();

                    NetworkService.forgetNetwork(row.network);
                }

                // Walking the ring off the end of the window scrolls it by one
                // instead of handing the move on. Only the rows on screen exist
                // as items, so without this a sixth network could not be reached
                // with the keyboard at all — the ring had nothing to walk onto
                // and wrapped around to the top of the surface instead. A row
                // that is not at an edge, or a window already at its end,
                // declines and the ring moves normally. See
                // IslandModule.scrollSelection.
                function keyboardScroll(direction) {
                    if (direction > 0 && row.index === root.rows.length - 1)
                        return root.scrollBy(1);
                    if (direction < 0 && row.index === 0)
                        return root.scrollBy(-1);

                    return false;
                }

                Tooltip {
                    text: (row.network?.known ?? false)
                        ? "Right click to forget this network"
                        : root.statusFor(row.network)
                }
            }
        }

        // Nothing in range. One row's worth, so the surface still looks like a
        // list rather than collapsing to a header and leaving the chevron
        // looking like it failed.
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
                // reads. Same note as the device lists' row icons.
                Icon {
                    anchors.verticalCenter: parent.verticalCenter

                    name: NetworkService.wifiEnabled ? "wifi" : "wifi-off"
                    size: Config.controlGroupGlyphSize
                    color: Config.foregroundColor
                    opacity: 0.4
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter

                    text: NetworkService.wifiEnabled
                        ? "Looking for networks" : "Turn Wi-Fi on to scan"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.45)
                }
            }
        }

        // ---- the passphrase ------------------------------------------------
        //
        // A sibling of the rows, positioned under the one that is asking.
        //
        // **One field, and never reparented into a delegate**, which is the
        // thing to keep if this is touched: a scan republishes the network list
        // every few seconds, destroying every row item — and destroying an item
        // destroys its children, so a field living inside a row would lose the
        // characters typed into it and the keyboard focus it holds, mid-password,
        // for no reason the user could see.
        Rectangle {
            id: field

            anchors.left: parent.left
            anchors.right: parent.right

            y: root.authY
            height: Config.controlPickerAuthHeight

            // Out of the input path and out of the keyboard ring when no row is
            // asking. `visible` rather than `enabled` for the reason the whole
            // panel uses it (DI-008).
            visible: root.authShown
            radius: height / 2

            color: psk.activeFocus
                ? Qt.alpha(Config.foregroundColor, 0.16)
                : Qt.alpha(Config.foregroundColor, 0.08)

            Behavior on color {
                ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }

            Icon {
                id: padlock

                anchors.left: parent.left
                anchors.leftMargin: Config.controlPickerAuthInset
                anchors.verticalCenter: parent.verticalCenter

                name: "lock"
                size: Config.controlGroupGlyphSize
                color: Config.foregroundColor
                opacity: 0.45
            }

            TextInput {
                id: psk

                anchors.left: padlock.right
                anchors.leftMargin: 8
                anchors.right: join.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                font.pixelSize: 12
                color: Config.foregroundColor
                selectByMouse: true
                selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
                selectedTextColor: Config.backgroundColor
                clip: true

                // Dots, which is the one thing this field does differently from
                // every other text input in the island. `PasswordEchoOnEdit`
                // rather than `Password`: the character just typed shows for a
                // moment and then becomes a dot, which is what makes a long WPA
                // key typable at all.
                echoMode: TextInput.PasswordEchoOnEdit
                passwordCharacter: "•"
                passwordMaskDelay: 600

                // Enter joins. Escape hands the keyboard back *and* withdraws
                // the question, which is one step further than the clock panel's
                // task input goes — there the field is a mode you leave and come
                // back to, here it is a question about one network. Pressing
                // Escape again then leaves the picker, as it does everywhere
                // else in the island.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        IslandService.interact();
                        root.submitPsk();
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Escape) {
                        psk.text = "";
                        psk.focus = false;
                        ControlService.clearAuth();
                        event.accepted = true;
                    }
                }

                Text {
                    anchors.fill: parent

                    visible: psk.text === ""
                    text: "Password for " + root.authSsid
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }

            // The pointer's way in, for a hand that is already on the mouse
            IconButton {
                id: join

                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter

                // Named as well as drawn. A bare check beside a password field
                // is the one button in this panel whose meaning depends
                // entirely on guessing what the tick commits to — and the
                // field it sits beside anchors its right edge to this, so the
                // word costs the input a few characters and nothing else.
                width: join.implicitWidth
                height: Config.controlPickerAuthHeight - 4

                icon: "check"
                label: "Join"
                labelSize: Config.controlTabLabelSize
                iconSize: 14
                buttonColor: "transparent"

                onClicked: {
                    IslandService.interact();

                    if (psk.text !== "")
                        root.submitPsk();
                    else
                        psk.forceActiveFocus();
                }

                Tooltip { text: "Join this network" }
            }
        }
    }
}
