// The row delegate reads ids from this file — `root`, `list`. Bound makes
// those captures explicit and checkable instead of resolved through the
// creation context at runtime, which is the mechanism behind the standing
// delegate warnings in the notification views (DI-021). Same reasoning, and
// the same requirement (`required property` on every model property), as
// MenuView and ControlDeviceList.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One group of actions, as a surface of its own: the control centre's second
// level.
//
// The Power group, the screenshot modes, a recording's options. These used to
// be a row of 24px circles — in the island's own actions view, and then briefly
// as a strip under the toggle grid — and a circle can carry a glyph and a tint
// and nothing else. Which is the same argument that made the quick settings
// tiles: a *row* can say what the action is called, what it will do and what it
// is currently set to, and a group of four to six of them is a list, not a
// control.
//
// So entering a group changes what the island *is*: the panel's grid and
// sliders slide out, this takes the pill at its own height, and leaving it
// brings them back (see ControlView's two layers). The island already morphs
// between surfaces that way — the launcher, an icon's menu, the notification
// centre — and a group is simply the smallest of them.
//
// It renders the catalogue and owns nothing. Which group is open is
// `ControlService.group`; what a row does when clicked is
// `ActionsService.activate`, the same call every other surface makes; and the
// rows themselves are `ActionsService.groupNodes`, filtered and ordered by the
// catalogue. Nothing here names an action.
Item {
    id: root

    // No padding properties here, unlike the views that are their own slot:
    // this is a *layer inside* ControlView, and the pill takes its padding from
    // that one. Two copies would be two places to disagree about the panel.

    // The group on screen, and the rows it draws. Null and empty when nothing
    // is open, which is what lets this layer stay in the scene with no height
    // rather than being created and destroyed around the panel.
    readonly property var node: ActionsService.node(ControlService.group)
    readonly property var rows: ActionsService.groupNodes(ControlService.group)

    readonly property string title: root.node !== null ? root.node.label : ""
    readonly property string hint: root.node !== null ? root.node.hint : ""
    readonly property string icon: root.node !== null ? root.node.icon : ""

    // What the keyboard ring will find in here. The rows are a Repeater over a
    // JS array, so opening a different group *destroys* one set of row items
    // and builds another — and a ring target that is neither null nor alive
    // draws a zero-size box with a NaN radius. IslandModule watches this the
    // same way it watches MenuView's rows.
    readonly property var ringContents: root.rows

    // ---- the surface's own height ----------------------------------------
    //
    // A step function of state, like the panel's: the header, the rows it has,
    // and the gaps between them. The pill eases to it through its own Behavior
    // (R-C2), so this must never be read back off an animated child — see the
    // note on ControlView.implicitHeight, which is the same rule and the
    // reason DI-004 exists.
    readonly property real rowsHeight: root.rows.length === 0 ? 0
        : root.rows.length * Config.controlGroupRowHeight
          + (root.rows.length - 1) * Config.controlGroupRowSpacing

    implicitWidth: Config.controlWidth
    implicitHeight: Config.controlGroupHeaderHeight
        + Config.controlGroupHeaderGap + root.rowsHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // ---- the header ------------------------------------------------------
    //
    // The group's own icon in a circle, then its name and the line the
    // catalogue already writes for it ("Lock, suspend, reboot, shut down").
    //
    // The circle is the same size the rows use, so the header reads as the
    // group its rows belong to. Not nested into the panel's corner the way the
    // icon menu's indicator is — see the note in Config: that needs a 16px
    // badge here, which cannot hold a legible glyph.
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.controlGroupHeaderHeight

        Rectangle {
            id: badge

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            width: Config.controlGroupHeaderHeight
            height: Config.controlGroupHeaderHeight
            radius: width / 2
            color: Qt.alpha(Config.foregroundColor, 0.12)

            Loader {
                anchors.centerIn: parent

                // An Icon with an empty name resolves `icons/.svg` and logs the
                // failed read whether or not it is visible, and this layer
                // stays in the scene with no group open — so it is loaded
                // rather than hidden. Same note as ControlSlider's icon.
                active: root.icon !== ""

                sourceComponent: Component {
                    Icon {
                        name: root.icon
                        size: Config.controlGroupGlyphSize
                        color: Config.foregroundColor
                    }
                }
            }
        }

        Column {
            anchors.left: badge.right
            anchors.leftMargin: Config.controlGroupRowGap
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            spacing: 0

            Text {
                width: parent.width

                text: root.title
                font.pixelSize: 13
                color: Config.foregroundColor
                elide: Text.ElideRight
            }

            Text {
                width: parent.width

                visible: root.hint !== ""
                text: root.hint
                font.pixelSize: 11
                color: Qt.alpha(Config.foregroundColor, 0.5)
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }

    // ---- the rows --------------------------------------------------------

    Column {
        id: list

        anchors.top: header.bottom
        anchors.topMargin: Config.controlGroupHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.controlGroupRowSpacing

        Repeater {
            model: root.rows

            Item {
                id: row

                required property var modelData

                readonly property var node: row.modelData

                // What this row *is*, read off the node's kind. `ActionButton`
                // used to map these five kinds onto five *controls* (a button,
                // a toggle, a hold, a cycle, a divider); this maps them onto
                // one row shape instead, because a list of rows is what a group
                // of four to six actions wants to be. That file is gone with
                // the row it drew.
                readonly property string kind: row.node.kind
                readonly property bool toggle: row.kind === "toggle"
                readonly property bool cycle: row.kind === "cycle"
                readonly property bool confirm: row.kind === "confirm"
                readonly property bool submenu: row.kind === "submenu"
                readonly property bool separator: row.kind === "separator"

                // An action that cannot be performed is dim and inert rather
                // than absent — see IslandAction.ready for why dimming rather
                // than hiding.
                readonly property bool usable: row.node.ready

                // A node may swap its glyph while the thing it controls is on:
                // a running recording is a red square, not a lit video icon.
                readonly property string glyph:
                    row.node.active && row.node.activeIcon !== ""
                        ? row.node.activeIcon : row.node.icon

                // Whether the node is asking for its own tint right now.
                // Opt-in by alpha, so a node that names no colour gets the
                // island's monochrome styling.
                readonly property color accent: row.node.accentColor.a > 0
                    ? row.node.accentColor : Config.foregroundColor

                width: list.width
                height: Config.controlGroupRowHeight

                opacity: row.usable ? 1 : 0.4

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                }

                // A separator divides the rows rather than underlining them:
                // a hairline inset to the text column, like the icon menu's.
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Config.controlGroupRowInset
                    anchors.rightMargin: Config.controlGroupRowInset

                    visible: row.separator
                    height: 1
                    color: Qt.alpha(Config.foregroundColor, 0.15)
                }

                // The row's own surface: a rounded bed, a brightness step on
                // hover and press like every other list in the island, and —
                // for the destructive actions — the hold's progress sweeping
                // across it.
                Rectangle {
                    id: bed

                    anchors.fill: parent

                    visible: !row.separator
                    radius: Config.controlGroupRowRadius
                    clip: true

                    color: area.pressed && !row.confirm
                        ? Qt.alpha(Config.foregroundColor, 0.16)
                        : area.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.09)
                            : Qt.alpha(Config.foregroundColor, 0.04)

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }

                    // The hold, as a fill rather than a ring.
                    //
                    // HoldToConfirmButton draws its progress as a ring around a
                    // circle, which is the right shape for a 24px button and
                    // the wrong one for a 40px row — so the row fills from the
                    // leading edge instead, in the danger accent, and the
                    // gesture reads as "this is arming" either way. The timing
                    // is the same, because it is the same contract: a complete
                    // hold fires, an early release drains.
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom

                        visible: row.confirm && area.progress > 0
                        width: parent.width * area.progress
                        color: Qt.alpha(Config.dangerColor, 0.3)
                    }
                }

                // The glyph, in a circle like the device list's rows, so a row
                // here and a row there read as the same kind of thing.
                Rectangle {
                    id: icon

                    anchors.left: parent.left
                    anchors.leftMargin: Config.controlGroupRowInset
                    anchors.verticalCenter: parent.verticalCenter

                    visible: !row.separator
                    width: Config.controlGroupIconSize
                    height: Config.controlGroupIconSize
                    radius: width / 2

                    // Lit for an active toggle, the same white circle with a
                    // dark glyph the tiles and the island's other toggles use —
                    // so "this is the mode that is on" looks the same in the
                    // grid and in here.
                    color: row.node.active
                        ? row.accent : Qt.alpha(Config.foregroundColor, 0.12)

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }

                    Loader {
                        anchors.centerIn: parent

                        active: row.glyph !== ""

                        sourceComponent: Component {
                            Icon {
                                name: row.glyph
                                size: Config.controlGroupGlyphSize
                                color: row.node.active
                                    ? Config.backgroundColor
                                    : (area.holding ? Config.dangerColor
                                                    : Config.foregroundColor)

                                Behavior on color {
                                    ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                                }
                            }
                        }
                    }
                }

                // The name, and the line the catalogue writes under it. Two
                // lines when there is a hint and one centred line when there is
                // not, so a group whose actions need no explaining does not
                // draw a column of empty second lines.
                Column {
                    anchors.left: icon.right
                    anchors.leftMargin: Config.controlGroupRowGap
                    anchors.right: value.left
                    anchors.rightMargin: Config.controlGroupRowGap
                    anchors.verticalCenter: parent.verticalCenter

                    visible: !row.separator
                    spacing: 1

                    Text {
                        width: parent.width

                        text: row.node.label
                        font.pixelSize: 12
                        color: Config.foregroundColor
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width

                        visible: row.node.hint !== ""
                        text: row.node.hint
                        font.pixelSize: 11
                        color: Qt.alpha(Config.foregroundColor, 0.5)
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                // The trailing column: what the row is *set to*. A cycle shows
                // its value, a toggle a tick, a submenu the chevron that says
                // there is another level behind it. Nothing for a plain action,
                // which is the point of the column — a row with something on
                // the right is a row with state.
                Item {
                    id: value

                    anchors.right: parent.right
                    anchors.rightMargin: Config.controlGroupRowInset
                    anchors.verticalCenter: parent.verticalCenter

                    visible: !row.separator
                    width: Math.max(valueText.implicitWidth, Config.controlGroupGlyphSize)
                    height: Config.controlGroupGlyphSize

                    Text {
                        id: valueText

                        anchors.centerIn: parent

                        visible: row.cycle
                        text: row.cycle && row.node.valueText !== null
                            ? row.node.valueText(row.node.value)
                            : String(row.node.value)
                        font.pixelSize: 11
                        font.bold: true
                        color: Config.foregroundColor
                        opacity: row.node.values.length > 0
                            && row.node.value !== row.node.values[0] ? 1 : 0.45
                    }

                    Loader {
                        anchors.centerIn: parent

                        active: row.toggle && row.node.active

                        sourceComponent: Component {
                            Icon {
                                name: "check"
                                size: Config.controlGroupGlyphSize
                                color: Config.foregroundColor
                            }
                        }
                    }

                    Loader {
                        anchors.centerIn: parent

                        active: row.submenu

                        sourceComponent: Component {
                            Icon {
                                name: "tray-chevron"
                                size: Config.controlGroupGlyphSize
                                rotation: 180
                                color: Config.foregroundColor
                                opacity: 0.5
                            }
                        }
                    }
                }

                // One target per row, for both inputs.
                //
                // Hidden rather than disabled for a separator and for an
                // action that cannot run, so each is out of the input path
                // *and* out of the keyboard ring — which walks on `visible`
                // alone, and for which `enabled: false` would not be enough
                // anyway (agent guide §6 pitfall 1).
                MouseArea {
                    id: area

                    anchors.fill: parent

                    visible: !row.separator && row.usable
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton

                    // The corner this row's bed actually wears, so the keyboard
                    // ring traces the row instead of guessing a capsule from
                    // its proportions (see IslandModule.selectionRing)
                    property real keyboardRadius: Config.controlGroupRowRadius

                    // ---- the hold, for the destructive actions ------------
                    //
                    // Logging out, rebooting and shutting down throw away
                    // unsaved work, so each is a press-and-hold and the hold is
                    // the confirmation — there is no dialog. The three signals
                    // are HoldToConfirmButton's own contract, named the same
                    // way on purpose: IslandModule.isHoldItem looks for
                    // `beginHold`/`endHold` and arms a keyboard hold through
                    // them, so Enter held on one of these rows confirms exactly
                    // as the pointer does.
                    property real progress: 0
                    property bool holding: false
                    property bool fired: false

                    signal held()

                    function beginHold() {
                        if (area.holding)
                            return;

                        area.fired = false;
                        area.holding = true;
                    }

                    function endHold() {
                        area.holding = false;
                        area.fired = false;
                    }

                    onHoldingChanged: {
                        if (area.holding) {
                            fill.restart();
                            drain.stop();
                        } else {
                            fill.stop();
                            drain.restart();
                        }
                    }

                    onProgressChanged: {
                        if (area.progress < 1 || area.fired)
                            return;

                        area.fired = true;
                        area.held();
                    }

                    onHeld: ActionsService.activate(row.node)

                    onPressed: {
                        if (!row.confirm)
                            return;

                        // The press is island input in its own right: without
                        // this, holding for most of a second with the pointer
                        // still would let the idle countdown hide the island
                        // mid-confirmation.
                        IslandService.interact();
                        area.beginHold();
                    }

                    onReleased: area.endHold()
                    onCanceled: area.endHold()

                    // Takes no argument: the keyboard ring activates a
                    // MouseArea target by calling clicked(null), and the row
                    // does the same thing whichever input reached it. A
                    // confirm row does nothing here — its hold is what fires.
                    onClicked: {
                        if (row.confirm)
                            return;

                        ActionsService.activate(row.node);
                    }

                    // Fills over the hold's duration, and drains quickly on
                    // release — driven by timers rather than an animated
                    // binding so every hold fills at the same pace no matter
                    // how the previous one ended. Same shape, and the same
                    // numbers, as HoldToConfirmButton.
                    Timer {
                        id: fill

                        interval: 16
                        repeat: true
                        triggeredOnStart: true

                        onTriggered: {
                            area.progress = Math.min(1, area.progress
                                + interval / Config.controlGroupHoldDuration);

                            if (area.progress >= 1)
                                fill.stop();
                        }
                    }

                    Timer {
                        id: drain

                        interval: 16
                        repeat: true

                        onTriggered: {
                            area.progress = Math.max(0, area.progress - interval / 180);

                            if (area.progress <= 0)
                                drain.stop();
                        }
                    }
                }
            }
        }
    }
}
