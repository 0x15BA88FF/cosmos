import QtQuick

import "../../../config"
import "../../../services"

// The control centre's **System** page: what this machine does to itself.
//
// Notifications, idle behaviour, the power profile, gaming mode, the keyboard
// daemon, and the input devices. Six tiles, with two slots spare — which is the
// page that decides the panel's height budget, so the spare room is real and the
// next setting that wants to be here has one.
//
// Two settings that were here have left for places that suit them better, and
// both are worth recording. **Night light** is a button beside the brightness
// slider now: it is a second control over how the screen looks *right now*,
// which is what the mutes beside volume and the mic are, and its warmth expands
// under that slider the way a device list does. **Theme** is a launcher mode: a
// colour scheme is something you pick from a list by looking at it, and a list
// that will grow past three entries does not belong in a grid of two-line
// tiles.
//
// **Two of these tiles wear a chevron, and that is the page's own lesson in this
// panel's vocabulary.** Power mode is one of three, and the tile cycles while
// the chevron opens the group that names all three — so the quick gesture stays
// quick and the deliberate one stays possible. Input devices has no action of
// its own at all: there are two flags behind it and nothing applies either yet,
// so the tile is a way in rather than a control, and its body opens the group
// like its chevron does.
//
// The last of those replaced two tiles. Touchpad and Screen input each had a slot
// on the old grid's last page, each saying "No backend yet" — two of the fourteen
// settings in this panel spent on controls that do nothing. One tile that says it
// once, over a group holding both, is the shape that page budget is for.
//
// It renders service state and owns none of it: the profile is
// power-profiles-daemon's through TogglesService, the theme is ThemeService's,
// DND is NotificationService's. Every gesture calls out.
Item {
    id: root

    // As tall as the grid's own rows, so the panel ends under the last tile
    // — see the note on ControlTileGrid.implicitHeight for what that replaced.
    implicitHeight: grid.implicitHeight

    // ---- the status lines -------------------------------------------------

    readonly property string alwaysAwakeStatus: {
        if (!ToolsService.has("systemd-inhibit"))
            return "Unavailable";
        return TogglesService.alwaysAwake ? "On" : "Off";
    }

    // The status says what the *lid* does, not what the toggle is, because
    // that is the question being asked. "On" over a tile called Closed lid
    // reads as "the lid is closed", which is the one thing it never means.
    readonly property string lidAwakeStatus: {
        if (!ToolsService.has("systemd-inhibit"))
            return "Unavailable";
        return TogglesService.lidAwake ? "Stays awake" : "Suspends";
    }

    // ---- the power-profile tile -------------------------------------------

    readonly property string powerProfileIcon:
        TogglesService.powerProfile === "savings" ? "leaf"
        : TogglesService.powerProfile === "performance" ? "zap" : "scale"

    // Steps savings → balanced → performance → savings, skipping a profile the
    // firmware does not offer so the cycle cannot land on a write
    // power-profiles-daemon would refuse.
    function cyclePowerProfile(): void {
        const order = TogglesService.hasPerformanceProfile
            ? ["savings", "balanced", "performance"]
            : ["savings", "balanced"];

        const at = order.indexOf(TogglesService.powerProfile);
        TogglesService.setPowerProfile(order[(at + 1) % order.length]);
    }

    ControlTileGrid {
        id: grid

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        ControlToggle {
            x: grid.cellX(0); y: grid.cellY(0)
            width: grid.cellWidth

            icon: "moon"
            label: "Do not disturb"
            status: NotificationService.dnd ? "On" : "Off"
            active: NotificationService.dnd

            onActivated: NotificationService.dnd = !NotificationService.dnd
        }

        ControlToggle {
            x: grid.cellX(1); y: grid.cellY(1)
            width: grid.cellWidth

            icon: "coffee"
            label: "Always awake"
            status: root.alwaysAwakeStatus
            active: TogglesService.alwaysAwake
            interactive: ToolsService.has("systemd-inhibit")

            onActivated: TogglesService.toggleAlwaysAwake()
        }

        // Into one of the two slots this page was keeping spare.
        //
        // Beside Always awake rather than folded into it: that one is about
        // the idle timer, this one is about the hinge, and they are held by
        // two separate logind inhibitors so either can be on alone — see
        // TogglesService for why that split is the whole point.
        ControlToggle {
            x: grid.cellX(6); y: grid.cellY(6)
            width: grid.cellWidth

            icon: "lid-closed"
            label: "Closed lid"
            status: root.lidAwakeStatus
            active: TogglesService.lidAwake
            interactive: ToolsService.has("systemd-inhibit")

            onActivated: TogglesService.toggleLidAwake()
        }

        // One of three, cycled by the tile and named by the group behind it.
        //
        // The cycle is what a tile can do that a circle could not — the status
        // line says which profile is on, so stepping through them is legible —
        // and the chevron is what a *cycle* cannot do: reach the third one
        // without passing through the second, on a machine where that write
        // changes the fan.
        ControlToggle {
            x: grid.cellX(2); y: grid.cellY(2)
            width: grid.cellWidth

            icon: root.powerProfileIcon
            label: "Power mode"
            status: TogglesService.powerProfileName

            // Lit when the profile is *not* balanced: balanced is the resting
            // default, so the circle says "you have moved this deliberately"
            // rather than "a profile is set", which is always true and therefore
            // says nothing.
            active: TogglesService.powerProfile !== "balanced"

            hasMore: true
            expanded: ControlService.group === "performance"

            onActivated: root.cyclePowerProfile()
            onOptions: ControlService.toggleGroup("performance")
        }

        ControlToggle {
            x: grid.cellX(3); y: grid.cellY(3)
            width: grid.cellWidth

            icon: "gamepad"
            label: "Gaming mode"
            status: GamingModeService.active ? "On" : "Off"
            active: GamingModeService.active

            // Only ever changes the shared state. The mode alert watches that
            // state, so a toggle from Steam or from the IPC pops the same card
            // as a click here.
            onActivated: GamingModeService.toggle()
        }

        ControlToggle {
            x: grid.cellX(4); y: grid.cellY(4)
            width: grid.cellWidth

            icon: "keyboard"
            label: "Kanata"
            status: KanataService.pending ? "…"
                : KanataService.active ? "On" : "Off"
            active: KanataService.active

            onActivated: KanataService.toggle()
        }

        // A way in rather than a control: the two flags behind it are real state
        // with their own IPC, and nothing applies either to a device yet, so
        // there is nothing for this tile's body to toggle. It opens the group
        // instead — which is also what its chevron does, because a control with
        // no action of its own has no second gesture to distinguish.
        ControlToggle {
            x: grid.cellX(5); y: grid.cellY(5)
            width: grid.cellWidth

            icon: InputDevicesService.touchpad ? "touchpad" : "monitor-off"
            label: "Inputs"

            // What is *off*, because that is the state worth reporting: both on
            // is the resting case and says nothing, and a tile that read "On"
            // when half the pointers were dead would be the lie this control
            // used to tell by saying "No backend yet".
            // Named while there is one to name, counted once there is more
            // than one: "touchpad off" says something a glance can use,
            // where "touchpad + screen off" is already the same word twice
            // and the next device added behind this tile would keep this
            // line growing with it, not what an 81px tile has room for (see
            // the page-level note above).
            status: {
                if (!InputDevicesService.probed)
                    return "…";

                const off = [];
                if (InputDevicesService.hasTouchpad && !InputDevicesService.touchpad)
                    off.push("touchpad");
                if (InputDevicesService.hasTouchscreen && !InputDevicesService.screenInput)
                    off.push("screen");

                if (off.length === 0)
                    return "All on";
                if (off.length === 1)
                    return off[0] + " off";

                return off.length + " inputs off";
            }

            // Lit when something is switched off, which is the state you want
            // to notice from across the panel — the inverse of a radio tile,
            // and the same way round the mutes are.
            active: (InputDevicesService.hasTouchpad && !InputDevicesService.touchpad)
                || (InputDevicesService.hasTouchscreen && !InputDevicesService.screenInput)
            activeColor: Config.amberColor

            hasMore: true
            expanded: ControlService.group === "input"

            onActivated: ControlService.toggleGroup("input")
            onOptions: ControlService.toggleGroup("input")
        }
    }
}
