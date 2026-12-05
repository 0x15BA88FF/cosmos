pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Airplane mode, and the radio gestures it has a rule about.
//
// The radios themselves are not owned here: Wi-Fi belongs to NetworkService
// and the adapter to BluetoothService, which are the domain owners and are
// where the native property writes live. What lives here is the one thing
// neither of them can own alone — airplane mode, which is a rule *about both*
// of them plus a memory of what they were before it engaged.
//
// So this service is where a control routes a radio toggle, rather than
// calling the two domain services directly. That is deliberate: "turning a
// radio on cancels airplane mode" is a property of the gesture, not of the
// radio, and it has to be applied by whoever performs the gesture. Observing
// the radios instead cannot work — turning airplane mode *off* switches a
// radio on, which would immediately cancel the mode that just ended and throw
// away the restore before it finished.
Singleton {
    id: root

    // Whether the user engaged airplane mode.
    //
    // Deliberately *not* derived from the radios being off, which is what
    // NetworkService.airplaneMode already reports for the connectivity
    // alerts. The two mean different things and both are wanted: "every radio
    // is off" is a state the alerts describe, while this is "the user asked
    // for airplane mode", which is the only thing that can say what to restore
    // when it is switched back off. A derived flag has no memory.
    property bool active: false

    // What the radios were when airplane mode engaged, so switching it off
    // puts back exactly that rather than switching everything on. Only
    // meaningful while `active`; `cancel()` discards them.
    property bool rememberedWifi: false
    property bool rememberedBluetooth: false

    readonly property bool wifiPresent: NetworkService.wifiPresent
    readonly property bool bluetoothPresent: BluetoothService.adapterPresent

    // Nothing to put in airplane mode on a machine with neither radio, so the
    // control hides rather than offering a switch with no effect
    readonly property bool available: root.wifiPresent || root.bluetoothPresent

    function setActive(on: bool): void {
        if (on === true)
            root.engage();
        else
            root.disengage();
    }

    function toggle(): void {
        root.setActive(!root.active);
    }

    // Remember, then switch both off. Remembering happens before either write,
    // so a radio switched off here is never mistaken for one the user had
    // already switched off.
    function engage(): void {
        if (root.active)
            return;

        root.rememberedWifi = NetworkService.wifiEnabled;
        root.rememberedBluetooth = BluetoothService.enabled;
        root.active = true;

        NetworkService.setWifiEnabled(false);
        BluetoothService.setEnabled(false);
    }

    // Put back exactly what was remembered — including off, for a radio that
    // was already off when airplane mode engaged. Restoring "on" for both
    // would switch on a radio the user had deliberately left off.
    function disengage(): void {
        if (!root.active)
            return;

        root.active = false;

        NetworkService.setWifiEnabled(root.rememberedWifi);
        BluetoothService.setEnabled(root.rememberedBluetooth);
    }

    // Airplane mode stops applying, and the memory goes with it. Called when
    // the user brings a radio up by hand: the mode is over, but only the radio
    // they touched comes up, so the remembered pair must be discarded rather
    // than replayed.
    function cancel(): void {
        if (!root.active)
            return;

        root.active = false;
        root.rememberedWifi = false;
        root.rememberedBluetooth = false;
    }

    // ---- the radio gestures ---------------------------------------------
    //
    // Switching a radio *on* is also the gesture that ends airplane mode, so
    // these are the calls a control makes rather than the domain services'
    // own setters. Switching one off is not: airplane mode with one radio
    // already down is still airplane mode.

    function setWifiEnabled(on: bool): void {
        if (on === true)
            root.cancel();

        NetworkService.setWifiEnabled(on);
    }

    function toggleWifi(): void {
        root.setWifiEnabled(!NetworkService.wifiEnabled);
    }

    function setBluetoothEnabled(on: bool): void {
        if (on === true)
            root.cancel();

        BluetoothService.setEnabled(on);
    }

    function toggleBluetooth(): void {
        root.setBluetoothEnabled(!BluetoothService.enabled);
    }

    // Radio IPC, so the toggles and the airplane rules can be exercised
    // without clicking the island:
    //
    //   quickshell ipc call radio airplane true
    //   quickshell ipc call radio wifi true
    //   quickshell ipc call radio state
    IpcHandler {
        target: "radio"

        function airplane(on: bool): void { root.setActive(on); }
        function toggleAirplane(): void { root.toggle(); }

        function wifi(on: bool): void { root.setWifiEnabled(on); }
        function toggleWifi(): void { root.toggleWifi(); }

        function bluetooth(on: bool): void { root.setBluetoothEnabled(on); }
        function toggleBluetooth(): void { root.toggleBluetooth(); }

        // The fastest answer to "did the restore put back what it should
        // have?", which is otherwise invisible from outside
        function state(): string {
            return JSON.stringify({
                airplane: root.active,
                remembered: {
                    wifi: root.rememberedWifi,
                    bluetooth: root.rememberedBluetooth
                },
                wifi: {
                    present: root.wifiPresent,
                    enabled: NetworkService.wifiEnabled
                },
                bluetooth: {
                    present: root.bluetoothPresent,
                    enabled: BluetoothService.enabled
                }
            });
        }
    }
}
