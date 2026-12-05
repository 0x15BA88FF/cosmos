// The components below read `root` out of this file. Bound makes that capture
// explicit and checkable rather than resolved through the creation context at
// runtime, which is the mechanism behind the standing delegate warnings in the
// notification views (DI-021). Same reasoning as LauncherView and MenuView.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One action from the catalogue, drawn as whatever its kind says it is.
//
// This is the only place in the shell that maps an action's kind onto a
// control, and the only place an action's click is turned into a call. Both used
// to be written out per button, thirty-odd times, in ActionsView — which is
// what made `IslandService.interact()` a thing you could forget and a submenu
// something you opened by assigning a string.
//
// The controls themselves are the island's existing ones, unchanged: a kind is
// a choice between them, not a new widget.
Item {
    id: root

    required property QtObject node

    // The row's own metric. Everything in the actions row is a 24px circle.
    readonly property int size: 24

    // An action that cannot be performed is dim and inert rather than absent —
    // see IslandAction.ready for why dimming rather than hiding.
    readonly property bool usable: root.node.ready

    // ...and the keyboard ring steps over it, so Left/Right do not park the
    // selection on something Enter cannot activate. The ring reads this
    // property off the items it walks (IslandModule.collectKeyboardItems).
    property bool keyboardSkip: !root.usable || root.node.kind === "separator"

    // A node may swap its glyph while the thing it controls is on: a running
    // recording is a red square, not a lit video icon.
    readonly property string glyph:
        root.node.active && root.node.activeIcon !== ""
            ? root.node.activeIcon : root.node.icon

    readonly property string tip:
        root.node.tooltip !== "" ? root.node.tooltip : root.node.label

    // Whether the node is asking for its own tint right now. Opt-in by alpha,
    // so a node that never names a colour gets the island's monochrome styling.
    readonly property bool accented:
        root.node.active && root.node.accentColor.a > 0

    implicitWidth: loader.item !== null ? loader.item.implicitWidth : root.size
    implicitHeight: loader.item !== null ? loader.item.implicitHeight : root.size

    opacity: root.usable ? 1 : 0.35

    Behavior on opacity {
        NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    Loader {
        id: loader

        anchors.centerIn: parent

        sourceComponent: {
            switch (root.node.kind) {
            case "toggle": return toggleControl;
            case "confirm": return confirmControl;
            case "cycle": return cycleControl;
            case "separator": return separatorControl;
            case "custom": return root.node.delegate;
            default: return buttonControl;
            }
        }
    }

    // A custom node's own renderer is declared in the catalogue, so its
    // creation context is there and it cannot see this file's `root`. The node
    // is handed over as a binding instead — a delegate declares
    // `property QtObject node` and reads everything from it.
    Binding {
        target: loader.item
        property: "node"
        value: root.node
        when: loader.item !== null && root.node.kind === "custom"
    }

    // A plain action, and the stateful ones that are still one button: the
    // glyph and the tint carry the state, a click acts on it.
    Component {
        id: buttonControl

        IconButton {
            icon: root.glyph
            interactive: root.usable

            buttonColor: root.accented ? root.node.accentColor
                : Qt.alpha(Config.foregroundColor, 0.15)

            onClicked: ActionsService.activate(root.node)

            Tooltip { text: root.tip }
        }
    }

    Component {
        id: toggleControl

        ToggleButton {
            icon: root.glyph
            active: root.node.active
            interactive: root.usable

            // A toggle with no colour of its own gets the island's lit circle,
            // which is ToggleButton's own default.
            activeColor: root.node.accentColor.a > 0
                ? root.node.accentColor : Config.foregroundColor

            onClicked: ActionsService.activate(root.node)

            Tooltip { text: root.tip }
        }
    }

    // Destructive actions confirm through the hold itself. The press is island
    // input in its own right — without that, holding for most of a second with
    // the pointer still would let the idle countdown hide the island
    // mid-confirmation.
    Component {
        id: confirmControl

        HoldToConfirmButton {
            icon: root.glyph
            interactive: root.usable

            onPressStarted: IslandService.interact()
            onHeld: ActionsService.activate(root.node)

            Tooltip { text: root.tip }
        }
    }

    Component {
        id: cycleControl

        ActionCycleButton {
            interactive: root.usable

            // "Set" is anything but the first value in the list, which is the
            // inert one by convention — 0 seconds for the capture delays.
            on: root.node.values.length > 0
                && root.node.value !== root.node.values[0]

            text: root.node.valueText !== null
                ? root.node.valueText(root.node.value)
                : String(root.node.value)

            onClicked: ActionsService.activate(root.node)

            Tooltip { text: root.tip }
        }
    }

    // The divider between the groups of actions and the quick toggles. Wider
    // than the gap between buttons, with a short bar in the middle.
    Component {
        id: separatorControl

        Item {
            implicitWidth: 10
            implicitHeight: root.size

            Rectangle {
                anchors.centerIn: parent
                width: 2
                height: 12
                radius: 1
                color: Qt.alpha(Config.foregroundColor, 0.35)
            }
        }
    }
}
