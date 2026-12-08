import QtQuick

import "../../../config"
import "../../../services"

// The control centre's **System** page: what this machine does to itself.
//
// Notifications, the screen's warmth, idle behaviour, the power profile, the
// theme, gaming mode, the keyboard daemon, and the input devices. Eight tiles in
// eight slots — exactly full, which is the page that decides the budget: the
// next setting that wants to be here has to earn a slot, and two of them have
// already lost theirs to a level of their own.
//
// **Three of these tiles wear a chevron, and that is the page's own lesson in
// this panel's vocabulary.** Power mode and Theme are each one of three, and the
// tile cycles while the chevron opens the group that names all three — so the
// quick gesture stays quick and the deliberate one stays possible. Input devices
// has no action of its own at all: there are two flags behind it and nothing
// applies either yet, so the tile is a way in rather than a control, and its body
// opens the group like its chevron does.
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

    implicitHeight: Config.controlPageHeight

    // ---- the status lines -------------------------------------------------

    readonly property string nightLightStatus: {
        if (!ToolsService.has("hyprsunset"))
            return "Unavailable";
        return TogglesService.nightLight
            ? TogglesService.nightLightTemperature + "K" : "Off";
    }

    readonly property string alwaysAwakeStatus: {
        if (!ToolsService.has("systemd-inhibit"))
            return "Unavailable";
        return TogglesService.alwaysAwake ? "On" : "Off";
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

            icon: "sunset"
            label: "Night light"
            status: root.nightLightStatus
            active: TogglesService.nightLight
            interactive: ToolsService.has("hyprsunset")

            onActivated: TogglesService.toggleNightLight()
        }

        ControlToggle {
            x: grid.cellX(2); y: grid.cellY(2)
            width: grid.cellWidth

            icon: "coffee"
            label: "Always awake"
            status: root.alwaysAwakeStatus
            active: TogglesService.alwaysAwake
            interactive: ToolsService.has("systemd-inhibit")

            onActivated: TogglesService.toggleAlwaysAwake()
        }

        // One of three, cycled by the tile and named by the group behind it.
        //
        // The cycle is what a tile can do that a circle could not — the status
        // line says which profile is on, so stepping through them is legible —
        // and the chevron is what a *cycle* cannot do: reach the third one
        // without passing through the second, on a machine where that write
        // changes the fan.
        ControlToggle {
            x: grid.cellX(3); y: grid.cellY(3)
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
            x: grid.cellX(4); y: grid.cellY(4)
            width: grid.cellWidth

            icon: ThemeService.current !== null
                ? ThemeService.current.icon : "sun-moon"
            label: "Theme"
            status: ThemeService.themeName

            // Lit for a light theme rather than for "a theme is set", which is
            // always true: dark is the island's own resting look, so the circle
            // says "this machine is not wearing it".
            active: !ThemeService.dark

            hasMore: true
            expanded: ControlService.group === "theme"

            onActivated: ThemeService.nextTheme()
            onOptions: ControlService.toggleGroup("theme")
        }

        ControlToggle {
            x: grid.cellX(5); y: grid.cellY(5)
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
            x: grid.cellX(6); y: grid.cellY(6)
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
            x: grid.cellX(7); y: grid.cellY(7)
            width: grid.cellWidth

            icon: "touchpad"
            label: "Input devices"
            status: "No backend yet"

            hasMore: true
            expanded: ControlService.group === "input"

            onActivated: ControlService.toggleGroup("input")
            onOptions: ControlService.toggleGroup("input")
        }
    }
}
