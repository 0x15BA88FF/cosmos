import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects

import "../../config"
import "../../services"
import "../alerts"

import "views"

PanelWindow {
    id: island

    readonly property int maxWidth: 640
    readonly property int padding: 6
    readonly property int pillHeight: 36

    // Diameter of the small circle the pill opens from and collapses back to
    readonly property int circleDiameter: 12

    // Vertical room reserved under the pill for its drop shadow
    readonly property int shadowRoom: 40

    // Height of the hover strip that catches the cursor while the island
    // is hidden
    readonly property int hoverStripHeight: 4

    // Gap kept between the island pill and the alert stack while both show
    readonly property int alertGap: 12

    // The views ride a vertical conveyor. conveyorTarget is the settled
    // position in cycle steps, kept unwrapped so consecutive cycles never
    // jump; every effective view change (cycling, peeking, resets) advances
    // it by the shortest signed step count between the old and new views.
    // conveyor follows conveyorTarget through the Behavior below and is
    // what the slots read for their positions. The target is kept apart
    // from the visual value so an interrupted animation can never corrupt
    // the accumulator: advancing from the animated midway value would
    // freeze that midway stop as the new base and lose the rest of the
    // travel, drifting the conveyor off the active view
    property int conveyorTarget: 0

    property real conveyor: conveyorTarget

    // Only animates while the island shows: changes made while hidden —
    // mostly the reset back to the default view after a hide — snap into
    // place instead of sliding. The hidden pill is a tiny circle parked
    // off-screen, so a slide started there may not get a frame until the
    // island opens again, which would play the reset slide during the open
    // and show the wrong view first
    Behavior on conveyor {
        enabled: IslandService.shown
        NumberAnimation {
            duration: Config.animationDuration
            easing.type: Easing.OutCubic
        }
    }

    readonly property string view: IslandService.view

    // Seed with the initial view; the first onViewChanged assignment below
    // breaks this binding and takes over imperatively
    property string previousView: view

    onViewChanged: {
        const names = IslandService.views;
        const from = names.indexOf(previousView);
        const to = names.indexOf(view);
        if (from >= 0 && to >= 0) {
            const n = names.length;
            let d = (to - from + n) % n;
            if (d > n / 2)
                d -= n;
            conveyorTarget += d;
        }
        previousView = view;
    }

    anchors.top: true
    // Always mapped so the island area can catch hover while hidden
    visible: true
    implicitWidth: maxWidth
    // The window covers from the very top of the screen so the hover strip
    // can sit at y 0-4; the pill keeps its gap below it, and the alert
    // stack lives under the pill — taking the pill's spot while the island
    // is hidden and pushed down while it shows. shadowRoom is reserved
    // under both for their drop shadows
    //
    // The height reads the stack's target height, never its animated
    // height: resizing a Wayland window per animation frame forces a
    // buffer resync with the compositor on every frame, which stutters
    // everything the window shows. The surface jumps to its new size once
    // per stack change and the open/close motion plays out inside it
    implicitHeight: Math.max(
        Config.outerGap + pillHeight + island.shadowRoom,
        Config.outerGap + island.pillHeight + island.alertGap
            + alertStack.targetContentHeight + island.shadowRoom)
    margins.top: 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    // While hidden the island's input region is just a 4px strip at the
    // very top of the screen so it doesn't block the UI below; whenever the
    // island is visible (peeked or open) it covers the whole island so
    // hovering it keeps the island and its view state up. The alert stack
    // adds its own card-sized region so the cards are hoverable and
    // clickable while everything around them passes through
    mask: Region {
        Region { item: hoverCatcher }
        Region { item: alertStack }
    }

    IpcHandler {
        target: "island"

        function display(): void { IslandService.show(); }
        function hide(): void { IslandService.hide(); }
        function toggle(): void { IslandService.toggle(); }
        function cycle(): void { IslandService.cycle(); }
        function peek(name: string, ms: int): void { IslandService.peek(name, ms); }
        function interact(): void { IslandService.interact(); }
        function cycleScroll(direction: int): void { IslandService.cycleScroll(direction); }
        function isShown(): bool { return IslandService.shown; }
        function activeView(): string { return IslandService.view; }
    }

    Rectangle {
        id: hoverCatcher

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: pill.width
        height: IslandService.shown ? Config.outerGap + island.pillHeight : island.hoverStripHeight
        color: "transparent"

        // Hovering the catcher (the strip while hidden, the whole island
        // while open) opens it and keeps it open
        HoverHandler {
            onHoveredChanged: IslandService.hovered = hovered
        }

        // Left/middle clicks count as input and keep it open
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onTapped: IslandService.interact()
        }

        // Scroll anywhere on the island to cycle its view; scroll down cycles
        // forward and scroll up cycles back, with the input debounced so a
        // single scroll gesture results in one consistent cycle
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                IslandService.interact();
                IslandService.cycleScroll(wheel.angleDelta.y < 0 ? 1 : -1);
            }
        }
    }

    // Slots a view into the pill: the active view sits centered while the
    // inactive ones park just outside the pill's clip, above or below by
    // their conveyor distance. Switching views then plays as a vertical
    // conveyor: the outgoing view leaves through one edge while the
    // incoming one arrives through the other, in the cycle's direction
    component ViewSlot: Item {
        id: slot

        // Which service view this slot holds, e.g. "workspaces"
        required property string viewName

        readonly property bool active: IslandService.view === viewName

        // Signed conveyor distance from the active view: 0 for the active
        // view itself, up to ±length/2 at the wrap seam. The seam maps into
        // the positive half, so the one slot that wraps from one end of the
        // line to the other teleports at exactly |distance| = length/2 —
        // always outside the visible range below, no matter the view count
        readonly property real distance: {
            const names = IslandService.views;
            const n = names.length;
            let d = (names.indexOf(viewName) - island.conveyor) % n;
            d = ((d % n) + n) % n;
            if (d > n / 2)
                d -= n;
            return d;
        }

        // How much horizontal room this slot occupies right now: its own
        // width whenever it is visible inside the pill's clip, 0 once
        // parked outside it. The pill sizes itself to the widest visible
        // slot, so during a slide between views of different widths the
        // pill stays wide enough for the outgoing view until it is gone
        // and only then collapses onto the incoming one — a wide view is
        // never crushed mid-slide. At rest only the active slot is inside
        // the clip, so the resting width stays the active view's own
        readonly property real visibleWidth: Math.abs(distance) < 1 ? implicitWidth : 0

        anchors.fill: parent
        // Parked slots never take input, even mid-flight through the pill
        enabled: active

        // Only the active view and its immediate conveyor neighbors render;
        // everyone else hides instantly (no fade) — including the slot
        // teleporting across the wrap seam
        opacity: Math.abs(distance) <= 1 ? 1 : 0

        transform: Translate {
            // A full pill's travel clears the clip in either direction;
            // animation is driven by the conveyor's Behavior, not here
            y: slot.distance * (island.pillHeight + island.padding)
        }
    }

    Rectangle {
        id: pill

        anchors.horizontalCenter: parent.horizontalCenter
        // Opens as a small circle that slides down from behind the top
        // screen edge while expanding to its content size; closing reverses
        // it — the pill shrinks back to the circle and slides up out of view
        y: IslandService.shown ? Config.outerGap : -island.circleDiameter
        height: IslandService.shown ? island.pillHeight : island.circleDiameter
        // Pill width follows the widest slot currently visible inside the
        // clip: the active view's own width at rest, and during a slide the
        // wider of the outgoing and incoming views — see
        // ViewSlot.visibleWidth
        width: IslandService.shown
               ? Math.max(defaultSlot.visibleWidth, workspacesSlot.visibleWidth,
                          applicationsSlot.visibleWidth, actionsSlot.visibleWidth)
                 + island.padding * 2
               : island.circleDiameter
        // Clamped to height/2 so the small state is a perfect circle
        radius: Math.min(Config.cornerRadius, height / 2)
        color: Config.backgroundColor
        clip: true

        // All three share duration and easing so the pill morphs out of the
        // circle uniformly instead of one axis lagging behind the others
        Behavior on width { NumberAnimation { duration: Config.animationDuration; easing.type: Easing.OutCubic } }

        Behavior on y { NumberAnimation { duration: Config.animationDuration; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Config.animationDuration; easing.type: Easing.OutCubic } }

        ViewSlot {
            id: defaultSlot
            viewName: "default"
            implicitWidth: defaultView.implicitWidth

            DefaultView {
                id: defaultView
                anchors.centerIn: parent
            }
        }

        ViewSlot {
            id: workspacesSlot
            viewName: "workspaces"
            implicitWidth: workspacesView.implicitWidth

            WorkspacesView {
                id: workspacesView
                anchors.centerIn: parent
            }
        }

        ViewSlot {
            id: applicationsSlot
            viewName: "applications"
            implicitWidth: applicationsView.implicitWidth

            ApplicationsView {
                id: applicationsView
                anchors.centerIn: parent
            }
        }

        ViewSlot {
            id: actionsSlot
            viewName: "actions"
            implicitWidth: actionsView.implicitWidth

            ActionsView {
                id: actionsView
                anchors.centerIn: parent
            }
        }

        // ViewSlot {
        //     id: agentSlot
        //     viewName: "agent"
        //     implicitWidth: agentView.implicitWidth
        //
        //     AgentView {
        //         id: agentView
        //         anchors.centerIn: parent
        //     }
        // }
    }

    // Drop shadow behind the pill; mirrors its shape and size so the
    // shadow follows the pill's rounded corners
    RectangularShadow {
        id: pillShadow

        anchors.horizontalCenter: parent.horizontalCenter
        y: pill.y
        width: pill.width
        height: pill.height
        radius: pill.radius

        color: Qt.rgba(0, 0, 0, 0.4)
        blur: 16
        spread: 4
        offset: Qt.vector2d(0, 12)
        antialiasing: true

        // Render behind the pill itself
        z: -1

        opacity: IslandService.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Config.animationDuration; easing.type: Easing.OutCubic } }
    }

    // Alert / OSD cards under the island; one arrangement for both: the
    // stack takes the island's spot while it is hidden and is pushed below
    // it while the island shows, moving with the same animation
    AlertStack {
        id: alertStack

        anchors.horizontalCenter: parent.horizontalCenter

        y: IslandService.shown
            ? Config.outerGap + island.pillHeight + island.alertGap
            : Config.outerGap

        Behavior on y {
            NumberAnimation { duration: Config.animationDuration; easing.type: Easing.OutCubic }
        }
    }
}
