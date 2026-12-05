import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre: quick settings as a surface inside the island.
//
// An overlay view like the launcher and an icon's menu — out of the scroll
// cycle, entered deliberately (clicking the connectivity indicator), left
// through the island's back gesture — and panel-shaped while it is up.
//
// One vertical stack at a fixed content width: a 2x2 grid of toggles, then
// the brightness, volume and microphone sliders.
//
// Each control carries its own dim surface — a capsule behind a tile, the
// track behind a slider — and nothing groups them. There is no card around the
// grid and none around the sliders: a box around a set of controls that already
// have shapes of their own would be a second outline inside the island's, and
// the stack's spacing already says which controls belong together.
//
// This view renders service state and owns none of it. The radios are
// NetworkService's and BluetoothService's, airplane mode is RadioService's,
// the audio levels and devices are VolumeService's and AudioDevicesService's,
// brightness is BacklightService's, and which device list is expanded is
// ControlService's. Every gesture here calls out to one of them, which is what
// makes the system the single source of truth: a keybind or another
// application moving a level moves this panel, because there is no local copy
// for the two to disagree about (and see DI-016 — a view can be unloaded, a
// session must not be).
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.controlPadding
    readonly property real verticalPadding: Config.controlPadding

    // ---- hardware presence ----------------------------------------------
    //
    // Missing hardware hides its control rather than disabling it. A greyed
    // row still says "this machine can do this, but not now", which is a
    // different and wrong message on a desktop with no backlight or no
    // microphone — and a dead control the user can aim at is worse than one
    // that was never offered.
    //
    // The toggles are the exception: Wi-Fi and Bluetooth hold the grid's
    // shape, so they stay in place while absent and read "No adapter". A 2x2
    // grid that reflowed to 2x1 because Bluetooth is missing would move the
    // sliders underneath it, and the grid is also the clearest place to *say*
    // that a radio is absent.
    readonly property bool hasBacklight: BacklightService.ready

    // "Is there an audio control to show?" and "can its level be driven right
    // now?" are two different questions, and conflating them strands the user.
    //
    // Measured on this machine: the default source is EasyEffects' virtual
    // node, which publishes no audio interface — so `sourceReady` is false
    // while two real hardware microphones sit in the device list. Hiding the
    // whole control on `sourceReady` would have taken away the one thing that
    // fixes that, because the input list is reached by right-clicking the mic
    // slider.
    //
    // So presence is "is there anything to pick", and liveness is "can this
    // one be driven". A control whose device cannot report a level still
    // appears, dimmed, and still opens its list.
    readonly property bool sinkLive: VolumeService.sinkReady
    readonly property bool sourceLive: VolumeService.sourceReady

    readonly property bool hasOutput:
        root.sinkLive || AudioDevicesService.outputs.length > 0

    readonly property bool hasInput:
        root.sourceLive || AudioDevicesService.inputs.length > 0

    readonly property bool wifiPresent: NetworkService.wifiPresent
    readonly property bool bluetoothPresent: BluetoothService.adapterPresent

    // ---- the panel's own height -----------------------------------------
    //
    // Computed from state, deliberately, rather than read back off the
    // Column below — and this is the one thing in this file to understand
    // before changing it.
    //
    // `implicitHeight` is the pill's layout input: it reaches the panel
    // through the slot's `contentHeight` and the pill eases to it over
    // `durationStandard` through its own unconditional `Behavior on height`.
    // So it must be a *step* function of state. Reading it back off the
    // Column would make it a function of the device list's animated height,
    // which is the shape of DI-004 (a layout input derived from an animated
    // value) and the pill's Behavior would then be chasing a moving target:
    // the morph would take half again as long and stand still at one end of
    // it. Animating `implicitHeight` directly is DI-020, the same mistake
    // from the other side.
    //
    // The list's own height animates on exactly the same duration and easing,
    // started by the same state change — so the two stay in lockstep frame by
    // frame. That is what makes the content below the list push down at
    // precisely the rate the panel grows: one apparent motion, nothing
    // clipped at the bottom edge on the way, and no second animation chasing
    // the first.
    readonly property real togglesHeight:
        Config.controlTileHeight * 2 + Config.controlTileGap

    // Sliders present on this machine, which is what decides both the gaps
    // between them and the total
    readonly property int sliderCount:
        (root.hasBacklight ? 1 : 0) + (root.hasOutput ? 1 : 0) + (root.hasInput ? 1 : 0)

    readonly property real slidersHeight: root.sliderCount === 0 ? 0
        : root.sliderCount * Config.controlSliderHeight
          + (root.sliderCount - 1) * Config.controlSliderSpacing

    // The expanded list's contribution: its own target height, which already
    // carries the gap above it (see ControlDeviceList.openHeight). Read as a
    // sum rather than picked with a conditional because only one list can ever
    // be open — the other term is 0 by construction, and a sum cannot get the
    // choice wrong the way a chain of ifs can drift out of step with
    // ControlService.menu.
    readonly property real menuHeight:
        outputs.targetHeight + inputs.targetHeight

    // The section gap only exists when there is something on both sides of it
    readonly property real sectionGap:
        root.sliderCount > 0 ? Config.controlSectionGap : 0

    implicitWidth: Config.controlWidth
    implicitHeight: root.togglesHeight + root.sectionGap
        + root.slidersHeight + root.menuHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here, as one value that changes
    // whenever the set does.
    //
    // The tiles and the sliders are fixed, so the only moving part is the
    // device lists: expanding one adds its rows to the middle of the ring,
    // collapsing it takes them away, and a device appearing or disappearing
    // rebuilds the Repeater — which *destroys* the row items the ring is
    // holding references to. IslandModule watches this and re-walks, the same
    // way it watches MenuView's rows, because a ring target that is neither
    // null nor alive draws a zero-size box with a NaN radius.
    readonly property var ringContents:
        [ControlService.menu].concat(outputs.rows, inputs.rows)

    // ---- which device list is open --------------------------------------
    //
    // A list for hardware that is not there cannot open, so the hardware test
    // is folded in here once rather than at each of the three places that ask
    readonly property bool outputMenuOpen:
        root.hasOutput && ControlService.outputMenuOpen

    readonly property bool inputMenuOpen:
        root.hasInput && ControlService.inputMenuOpen

    // ---- tile status lines ----------------------------------------------

    readonly property string wifiStatus: {
        if (!root.wifiPresent)
            return "No adapter";
        if (!NetworkService.wifiEnabled)
            return "Off";
        if (NetworkService.activeSsid !== "")
            return NetworkService.activeSsid;
        return "Not connected";
    }

    readonly property string bluetoothStatus: {
        if (!root.bluetoothPresent)
            return "No adapter";
        if (!BluetoothService.enabled)
            return "Off";

        const devices = BluetoothService.connectedDevices;
        if (devices.length === 0)
            return "On";

        // One device is worth naming — it is almost always a headset, and the
        // name is the useful fact. Several are worth counting, because three
        // truncated names in an 11px line say less than "3 devices".
        if (devices.length === 1)
            return String(devices[0].deviceName || devices[0].name || "1 device");

        return devices.length + " devices";
    }

    // The hotspot needs a Wi-Fi interface to run on, and nmcli needs a name
    // for it — so "available" is "we resolved an interface", which is also
    // exactly the condition under which the nmcli call is worth making
    readonly property bool hotspotAvailable:
        root.wifiPresent && NetworkService.hotspotDevice !== ""

    readonly property string hotspotStatus: {
        if (!root.hotspotAvailable)
            return "No adapter";
        return NetworkService.hotspotActive ? "On" : "Off";
    }

    readonly property string airplaneStatus: {
        if (!RadioService.available)
            return "No radios";
        return RadioService.active ? "On" : "Off";
    }

    // ---- picking a device ------------------------------------------------
    //
    // Sets the default, then leaves the list up for a moment so the tick is
    // visibly on the row that was clicked before it goes. ControlService owns
    // that delay, because a view can be unloaded and a pending close must not
    // be.
    function pickOutput(node) {
        IslandService.interact();
        AudioDevicesService.setDefaultOutput(node);
        ControlService.picked();
    }

    function pickInput(node) {
        IslandService.interact();
        AudioDevicesService.setDefaultInput(node);
        ControlService.picked();
    }

    // The currently expanded list, or null. Used by the outside-click test
    // below; the rest of the view reads the two `*MenuOpen` flags.
    readonly property var openList: root.outputMenuOpen ? outputs
        : root.inputMenuOpen ? inputs : null

    // Whether a point in this view's coordinates is inside the open list.
    //
    // Measured imperatively at tap time rather than bound, because
    // `mapToItem()` is not reactive (agent guide §6 pitfall 8) — which is
    // exactly right here: the only moment the answer matters is the moment a
    // tap arrives, and then it is current.
    function insideOpenList(point): bool {
        const list = root.openList;
        if (!list)
            return false;

        const area = list.mapToItem(root, 0, 0, list.width, list.height);
        return point.x >= area.x && point.x <= area.x + area.width
            && point.y >= area.y && point.y <= area.y + area.height;
    }

    // Clicks on the panel's own background are content, not empty island
    // space: without this they fall through to the island's handler below the
    // pill, which dismisses the island (DI-036). Same guard StatusView,
    // LauncherView and MenuView use.
    //
    // It is also this surface's "outside click" for an open device list. A
    // `TapHandler` takes a passive grab and so fires *alongside* whatever is
    // above it, which is what makes that work at all: a click on a slider both
    // works the slider and dismisses a list belonging to the other one, where
    // a `MouseArea` — which only sees presses nothing above it accepted —
    // would leave the other's list open.
    //
    // The cost of firing alongside everything is that it also fires on a tap
    // on a device row, and closing the list there would throw away the whole
    // point of the pick delay: the tick moves to the row that was clicked, and
    // a list that vanished on the same frame would never show that it had. So
    // a tap inside the open list is not an outside click, and is left to the
    // row — whose own handler sets the default and schedules the close.
    //
    // Deliberately a geometric test and not a reliance on grab ordering: which
    // of a passive-grabbing handler and an overlapping MouseArea wins is
    // exactly the kind of thing this codebase has been bitten by twice
    // (DI-006, DI-008), and this way the answer does not depend on it.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: point => {
            IslandService.interact();

            if (point && root.insideOpenList(point.position))
                return;

            ControlService.closeMenu();
        }
    }

    Column {
        id: stack

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        spacing: root.sectionGap

        // ---- the toggle grid --------------------------------------------
        //
        // 2x2, with nothing behind it. Two rows of two, laid out as Rows
        // rather than a Grid so each cell's width is plainly half the panel
        // minus the gap — the status lines elide against that width, and a
        // layout that negotiated its own columns would let a long SSID widen
        // one column and narrow the other.
        Column {
            id: toggles

            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlTileGap

            readonly property real cellWidth:
                (toggles.width - Config.controlTileGap) / 2

            Row {
                spacing: Config.controlTileGap

                ControlToggle {
                    width: toggles.cellWidth

                    icon: "wifi"
                    offIcon: "wifi-off"
                    label: "Wi-Fi"
                    status: root.wifiStatus
                    active: NetworkService.wifiEnabled
                    interactive: root.wifiPresent

                    // Routed through RadioService rather than NetworkService:
                    // switching a radio *on* is also the gesture that cancels
                    // airplane mode, and that rule belongs to whoever performs
                    // the gesture — see RadioService.
                    onClicked: RadioService.toggleWifi()
                }

                ControlToggle {
                    width: toggles.cellWidth

                    icon: "bluetooth"
                    offIcon: "bluetooth-off"
                    label: "Bluetooth"
                    status: root.bluetoothStatus
                    active: BluetoothService.enabled
                    interactive: root.bluetoothPresent

                    onClicked: RadioService.toggleBluetooth()
                }
            }

            Row {
                spacing: Config.controlTileGap

                // The hotspot took the microphone's place here. Mic mute moved
                // beside the mic slider, where it belongs: it is the same
                // device as the slider and the two are read together, whereas
                // this grid is the connectivity one — Wi-Fi, Bluetooth,
                // hotspot, airplane — and the hotspot was the member of that
                // set that had nowhere to live.
                ControlToggle {
                    width: toggles.cellWidth

                    // No "off" variant of this glyph exists in the icon set,
                    // and none is needed: the circle's fill carries on/off for
                    // every tile, and the crossed-out Wi-Fi and Bluetooth
                    // glyphs are an extra rather than the only signal.
                    icon: "radio-tower"
                    label: "Hotspot"
                    status: root.hotspotStatus
                    active: NetworkService.hotspotActive
                    interactive: root.hotspotAvailable

                    onClicked: NetworkService.toggleHotspot()
                }

                ControlToggle {
                    width: toggles.cellWidth

                    icon: "plane"
                    label: "Airplane"
                    status: root.airplaneStatus
                    active: RadioService.active
                    interactive: RadioService.available

                    // The warning accent rather than the island's usual active
                    // white: airplane mode is the one toggle here that
                    // switches *other* controls off, and that is worth
                    // distinguishing from a radio simply being on.
                    activeColor: Config.amberColor

                    onClicked: RadioService.toggle()
                }
            }
        }

        // ---- the sliders -------------------------------------------------
        //
        // One bare pill each. A slider that has a device list is wrapped with
        // it in a group of its own, so the list sits flush under the slider it
        // belongs to while the gap between *sliders* stays uniform.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlSliderSpacing

            // Brightness, with night light beside it. No device list: a
            // backlight has no alternatives to offer, so a right click here
            // deliberately does nothing rather than opening an empty one.
            Item {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasBacklight
                height: Config.controlSliderHeight

                ControlSlider {
                    anchors.left: parent.left
                    anchors.right: nightLight.left
                    anchors.rightMargin: Config.controlSideGap
                    anchors.verticalCenter: parent.verticalCenter

                    value: BacklightService.level
                    icon: root.brightnessIcon()

                    onMoved: level => BacklightService.setLevel(level)
                }

                // Night light rather than the dark theme, of the two toggles
                // TogglesService carries: this sits beside the brightness
                // slider, and what belongs next to "how bright is the screen"
                // is the other control over how the screen looks to the eye.
                // Application theming is a different subject.
                //
                // `sunset` is already this shell's glyph for it, in the
                // actions view and in the mode alert — one meaning, one icon.
                ToggleButton {
                    id: nightLight

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    width: Config.controlSideToggleSize
                    height: Config.controlSideToggleSize

                    icon: "sunset"
                    iconSize: Config.controlSideToggleGlyphSize
                    active: TogglesService.nightLight

                    onClicked: {
                        IslandService.interact();
                        TogglesService.toggleNightLight();
                    }

                    Tooltip { text: "Night light" }
                }
            }

            // Volume, with its output list
            Column {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasOutput
                spacing: 0

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right

                    height: Config.controlSliderHeight

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: outputMute.left
                        anchors.rightMargin: Config.controlSideGap
                        anchors.verticalCenter: parent.verticalCenter

                        // The slider's travel is 0..100%, not 0..maxLevel.
                        // Pipewire lets a node be driven to 150% and the OSD
                        // shows that, but a slider whose full travel was 150%
                        // would make 100% — the value that matters — an
                        // unmarked point two thirds of the way along it.
                        value: VolumeService.sinkVolume
                        icon: root.volumeIcon()

                        // Muted dims it but leaves it adjustable: a muted
                        // sink's level is still a real setting, and the mute
                        // is its own control now. A sink that cannot report a
                        // level at all is a different matter — it dims *and*
                        // stops taking input, but stays, so the output list it
                        // opens on a right click is still reachable.
                        dimmed: VolumeService.sinkMuted || !root.sinkLive
                        interactive: root.sinkLive

                        hasMenu: true
                        menuOpen: root.outputMenuOpen

                        onMoved: level => VolumeService.setVolume(level)
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("output");
                        }
                    }

                    // Output mute. Active means muted — the button is lit when
                    // the mute is *engaged*, which is what a mute control
                    // means by on. (The grid's tiles read the other way round,
                    // because there "on" is the radio being up; these are
                    // different questions and each is lit for its own answer.)
                    ToggleButton {
                        id: outputMute

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlSideToggleSize
                        height: Config.controlSideToggleSize

                        icon: VolumeService.sinkMuted ? "volume-x" : "volume-2"
                        iconSize: Config.controlSideToggleGlyphSize
                        active: VolumeService.sinkMuted
                        interactive: root.sinkLive

                        onClicked: {
                            IslandService.interact();
                            VolumeService.toggleMuted();
                        }

                        Tooltip {
                            text: VolumeService.sinkMuted ? "Unmute output" : "Mute output"
                        }
                    }
                }

                // Expands under the volume slider, pushing the microphone
                // slider below it down. It owns its own collapse, so the only
                // thing said here is which state it follows.
                ControlDeviceList {
                    id: outputs

                    anchors.left: parent.left
                    anchors.right: parent.right

                    open: root.outputMenuOpen
                    devices: AudioDevicesService.outputs
                    current: AudioDevicesService.defaultOutput

                    onPicked: node => root.pickOutput(node)
                }
            }

            // Microphone input, with its input list
            Column {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasInput
                spacing: 0

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right

                    height: Config.controlSliderHeight

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: micMute.left
                        anchors.rightMargin: Config.controlSideGap
                        anchors.verticalCenter: parent.verticalCenter

                        value: VolumeService.sourceVolume
                        icon: !root.sourceLive || VolumeService.sourceMuted
                            ? "mic-off" : "mic"

                        // Muted dims the slider, so "this is not picking
                        // anything up" is visible without the control being
                        // taken away — the gain is still a real setting while
                        // muted, and the mute is the button beside it.
                        //
                        // A source that cannot report a level at all also
                        // dims, and additionally stops taking input: a drag
                        // that moved nothing was the thing to avoid. It stays
                        // on screen though, and its right click still opens
                        // the input list, because picking another device is
                        // exactly the way out of that state.
                        dimmed: VolumeService.sourceMuted || !root.sourceLive
                        interactive: root.sourceLive

                        hasMenu: true
                        menuOpen: root.inputMenuOpen

                        onMoved: level => VolumeService.setSourceVolume(level)
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("input");
                        }
                    }

                    // Mic mute, moved here out of the 2x2 grid. It is the same
                    // device as the slider it sits beside, and the two are
                    // read together — "is the mic on, and how hot" is one
                    // question. The grid it left is the connectivity one, and
                    // the hotspot took the space.
                    ToggleButton {
                        id: micMute

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlSideToggleSize
                        height: Config.controlSideToggleSize

                        icon: VolumeService.sourceMuted ? "mic-off" : "mic"
                        iconSize: Config.controlSideToggleGlyphSize
                        active: VolumeService.sourceMuted
                        interactive: root.sourceLive

                        onClicked: {
                            IslandService.interact();
                            VolumeService.toggleSourceMuted();
                        }

                        Tooltip {
                            text: VolumeService.sourceMuted ? "Unmute microphone" : "Mute microphone"
                        }
                    }
                }

                // Only one list can be open at a time, which
                // ControlService.menu makes true by construction rather than
                // by these two watching each other.
                ControlDeviceList {
                    id: inputs

                    anchors.left: parent.left
                    anchors.right: parent.right

                    open: root.inputMenuOpen
                    devices: AudioDevicesService.inputs
                    current: AudioDevicesService.defaultInput

                    onPicked: node => root.pickInput(node)
                }
            }
        }
    }

    // ---- level-dependent icons -------------------------------------------
    //
    // The same thresholds the volume and backlight OSDs use, so the glyph in
    // the knob and the glyph on the alert card never disagree about what a
    // level looks like.

    function volumeIcon(): string {
        if (!root.sinkLive || VolumeService.sinkMuted
                || VolumeService.sinkVolume <= 0)
            return "volume-x";
        return VolumeService.sinkVolume < 0.5 ? "volume-1" : "volume-2";
    }

    function brightnessIcon(): string {
        const level = BacklightService.level;
        if (level < 1 / 3)
            return "sun-dim";
        if (level < 2 / 3)
            return "sun-medium";
        return "sun";
    }
}
