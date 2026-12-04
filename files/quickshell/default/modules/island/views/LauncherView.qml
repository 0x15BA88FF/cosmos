// Nested components here (the caret delegate, the row delegate) read ids from
// this file — `root`, `input`, `list`. Bound makes those captures explicit and
// checkable instead of resolved through the creation context at runtime, which
// is the mechanism behind the standing delegate warnings in the notification
// views (DI-021). New to this file rather than the whole shell on purpose: it
// requires every delegate to declare its model properties `required`, which
// the launcher's do.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The omni launcher, as a surface inside the island.
//
// It is an overlay view, not a cycle view: the island morphs into it and back,
// and while it is up it owns the keyboard outright — this is the only island
// surface that takes keystrokes as *text* rather than as navigation, so it
// handles its own keys instead of going through the island's keyboard ring
// (see IslandModule.activeViewRoot, which returns null for it).
//
// Mode, query, selection and results all live in LauncherService; this renders
// them and turns keys into calls on it.
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    //
    // The launcher declares its own padding at its ViewSlot, so the pill is
    // this content plus that padding on each side and the view never has to
    // know what the pill is doing.
    readonly property real horizontalPadding: Config.launcherPadding
    readonly property real verticalPadding: Config.launcherPadding

    // Whether the text field holds the keyboard. IslandModule folds this into
    // its own `keyboardActive`, which is otherwise defined as "the island's
    // key handler has focus" — and a focused text field makes that false,
    // which would have the island conclude it had lost the keyboard and start
    // fighting the compositor to take it back (see IslandModule).
    readonly property bool inputFocused: input.activeFocus

    readonly property var mode: LauncherService.activeMode
    readonly property color accent: root.mode !== null
        ? root.mode.accent : Config.foregroundColor

    readonly property int visibleCount: LauncherService.visibleResults.length

    // One row's worth of message stands in for an empty list, so entering a
    // mode that has nothing to show still looks like the launcher rather than
    // collapsing to a bare input
    readonly property bool showEmpty: LauncherService.count === 0

    readonly property real listHeight: root.showEmpty
        ? Config.launcherRowHeight
        : root.visibleCount * Config.launcherRowHeight
            + Math.max(0, root.visibleCount - 1) * Config.launcherRowSpacing

    // ---- width ----------------------------------------------------------
    //
    // The island grows only as far as the content needs, which means actually
    // measuring the content. `FontMetrics.advanceWidth` does it in a plain
    // binding over the *visible* rows — at most Config.launcherMaxRows of
    // them, because the list is windowed — so this stays eight string
    // measurements per keystroke rather than one per installed application.
    //
    // Measuring the delegates instead would have meant reading
    // `repeater.itemAt(i)`, which is not reactive (agent guide §6 pitfall 8)
    // and would need a layoutTick to chase.
    readonly property real rowChrome: Config.launcherRowInset * 2
        + Config.launcherIconSize + Config.launcherRowGap

    readonly property real rowsWidth: {
        let widest = 0;
        const rows = LauncherService.visibleResults;

        for (let i = 0; i < rows.length; i++) {
            const item = rows[i];
            const text = Math.max(
                labelMetrics.advanceWidth(String(item.label ?? "")),
                sublabelMetrics.advanceWidth(String(item.sublabel ?? "")));
            const badge = String(item.badge ?? "") !== ""
                ? Config.launcherBadgeSize + Config.launcherRowGap : 0;

            widest = Math.max(widest, text + badge);
        }

        return widest > 0 ? widest + root.rowChrome : 0;
    }

    // The input row wants room for the badge, a reasonable amount of query,
    // and the count — so a launcher with no results yet is still a sensible
    // shape rather than snapping to the minimum
    readonly property real inputWidth:
        Config.launcherIndicatorSize + 8
        + labelMetrics.advanceWidth(input.displayText + "MMMM")
        + 8 + counter.width

    implicitWidth: Math.max(
        Config.launcherMinWidth - root.horizontalPadding * 2,
        Math.min(Config.launcherMaxWidth - root.horizontalPadding * 2,
                 Math.max(root.rowsWidth, root.inputWidth)))

    implicitHeight: Config.launcherInputHeight + Config.launcherListGap + root.listHeight

    width: root.implicitWidth
    height: root.implicitHeight

    FontMetrics { id: labelMetrics; font.pixelSize: 13 }
    FontMetrics { id: sublabelMetrics; font.pixelSize: 10 }

    // Focus arrives with the surface. Bound rather than called once, so a
    // launcher reopened while the island is already up gets the keyboard
    // again, and `Qt.callLater` because the slot is still at opacity 0 (and so
    // not yet `visible`) on the frame the open is announced.
    Connections {
        target: IslandService

        function onLauncherOpenChanged() {
            if (IslandService.launcherOpen)
                Qt.callLater(() => input.forceActiveFocus());
        }
    }

    // Clicks on the launcher's own background are content, not empty island
    // space: without this they fall through to the island's dismissal handler
    // and close the launcher, which is how most of the notification centre
    // used to close the island (DI-036). Same guard StatusView uses.
    //
    // Left click is "back" — the mouse equivalent of Backspace, and now
    // literally the same call. It used to reach into LauncherService.goBack()
    // and stop at the launcher's own root; going through IslandService.back()
    // instead means the launcher background walks the one island-wide stack:
    // the mode trail, then out of the launcher, then — if the launcher is what
    // put the island on screen — off screen. Right click skips the trail and
    // closes outright, for anyone who just wants out without retracing every
    // mode they walked through.
    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: {
            IslandService.interact();
            if (!IslandService.back())
                IslandService.hide();
        }
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: IslandService.hide()
    }

    // Scrolling moves the selection through the list. It also has to *consume*
    // the wheel: the island's own handler sits below the pill and reads any
    // wheel event it is left as a view cycle, which would scroll the launcher
    // away mid-query. `Qt.NoButton` keeps this to wheel only, so row clicks
    // still reach the rows above it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton

        onWheel: wheel => {
            const dy = wheel.pixelDelta.y !== 0
                ? wheel.pixelDelta.y : wheel.angleDelta.y;
            if (dy === 0)
                return;

            IslandService.interact();
            LauncherService.moveSelection(dy < 0 ? 1 : -1);
        }
    }

    // ---- the input row --------------------------------------------------

    Item {
        id: inputRow

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Config.launcherInputHeight

        // The mode indicator: the prefix you typed, swapped for the thing it
        // meant. A circle holding one icon, and the only thing in the launcher
        // that wears the mode's accent.
        //
        // Its size is fixed, so entering a mode never shifts the input
        // sideways — it recolours the circle and changes the glyph. On the base
        // view it is the launcher's own mark in neutral grey, so the slot is
        // never empty and nothing moves when a mode is entered or left.
        //
        // Geometry: the circle nests into the panel's top-left corner
        // concentrically. The view is inset by `launcherPadding` on every side
        // (declared at its ViewSlot), so the circle's centre sits
        // `launcherPadding + launcherIndicatorSize / 2` from both edges — which
        // Config keeps equal to `launcherRadius`. Same centre as the corner, so
        // the gap between the circle and the corner is even all the way round.
        // `launcherInputHeight` equals the circle's diameter for the same
        // reason: a taller row would leave dead space above it.
        Rectangle {
            id: indicator

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            readonly property bool inMode: root.mode !== null

            width: Config.launcherIndicatorSize
            height: Config.launcherIndicatorSize
            radius: width / 2
            color: indicator.inMode
                ? Qt.alpha(root.accent, 0.25)
                : Qt.alpha(Config.foregroundColor, 0.10)

            Behavior on color {
                ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }

            // Opaque colours only — see the note on the row icons in
            // LauncherRow. The accent is already opaque; the neutral case uses
            // `opacity` rather than an alpha colour.
            Icon {
                anchors.centerIn: parent
                name: indicator.inMode ? root.mode.icon : "layout-grid-circles"
                size: 14
                color: indicator.inMode ? root.accent : Config.foregroundColor
                opacity: indicator.inMode ? 1 : 0.7
            }
        }

        TextInput {
            id: input

            anchors.left: indicator.right
            anchors.leftMargin: 8
            anchors.right: counter.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter

            font.pixelSize: 13
            color: Config.foregroundColor
            selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
            selectedTextColor: Config.foregroundColor
            selectByMouse: true
            clip: true
            focus: IslandService.launcherOpen

            // The service is the source of truth for the query, so every edit
            // is reported to it and the field then reconciled with whatever it
            // kept. That reconciliation is what makes the prefixes work: the
            // service consumes a leading ">" and keeps the rest, and the field
            // has to follow.
            //
            // It cannot be a `text:` binding, because typing would break it,
            // and it cannot rely on the service's change signal alone: typing
            // ">" into an empty field leaves the query "" either side of the
            // call, so there is no change to react to — yet the ">" still has
            // to come out of the field.
            onTextEdited: {
                LauncherService.setQuery(input.text);

                if (input.text !== LauncherService.query)
                    input.text = LauncherService.query;
            }

            Connections {
                target: LauncherService

                // Programmatic changes: a mode cycle, Backspace leaving a
                // mode, the reset on open
                function onQueryChanged() {
                    if (input.text !== LauncherService.query)
                        input.text = LauncherService.query;
                }
            }

            // Monochrome, like everything else that is not the indicator
            cursorDelegate: Rectangle {
                width: 2
                radius: 1
                color: Config.foregroundColor

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: input.activeFocus

                    NumberAnimation {
                        to: 0.15
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                    NumberAnimation {
                        to: 1
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                }
            }

            Keys.onPressed: event => root.handleKey(event)

            // What the field is for, which changes with the mode
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                visible: input.text === ""
                text: root.mode === null
                    ? "Search modes…"
                    : root.mode.id === "apps" ? "Search applications…" : root.mode.hint
                font.pixelSize: 13
                color: Qt.alpha(Config.foregroundColor, 0.35)
            }
        }

        // How many rows there are, so a query that narrows to one result says
        // so without the list having to be counted by eye
        Text {
            id: counter

            anchors.right: parent.right
            // Held off the edge: the view's own padding is tuned to nest the
            // indicator circle in the corner, which is tighter than a line of
            // text wants to sit
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter

            visible: LauncherService.count > 0
            text: LauncherService.count
            font.pixelSize: 10
            color: Qt.alpha(Config.foregroundColor, 0.4)
        }
    }

    // ---- the list -------------------------------------------------------

    Column {
        id: list

        anchors.top: inputRow.bottom
        anchors.topMargin: Config.launcherListGap
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.launcherRowSpacing

        Repeater {
            model: LauncherService.visibleResults

            LauncherRow {
                required property var modelData
                required property int index

                width: list.width
                item: modelData
                // The window's offset, so the row knows its place in the whole
                // result list rather than in the eight on screen — the
                // selection is an index into the former
                rowIndex: LauncherService.windowStart + index
            }
        }
    }

    // Empty state. Two different nothings, and the difference matters: a mode
    // that is in the registry but not built yet has to say so, or it reads as
    // a launcher that is broken.
    Item {
        anchors.top: inputRow.bottom
        anchors.topMargin: Config.launcherListGap
        anchors.left: parent.left
        anchors.right: parent.right
        height: Config.launcherRowHeight

        visible: root.showEmpty

        Row {
            anchors.centerIn: parent
            spacing: 8

            // Opaque colour, dimmed with opacity — see LauncherRow's icon note.
            // A cross only for an actual miss: "type an expression" is not a
            // failure, so it wears the mode's own glyph instead.
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: !LauncherService.modeReady
                    ? "coffee"
                    : LauncherService.emptyReason !== "" && root.mode !== null
                        ? root.mode.icon : "x"
                size: 14
                color: Config.foregroundColor
                opacity: 0.4
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter

                // Four different nothings, in the order they outrank each
                // other. The null check is load-bearing, not defensive noise:
                // `modeReady` being false does *not* imply there is a mode
                // object to name. During startup and a hot reload the service's
                // own bindings settle in an order that briefly reports
                // not-ready while `activeMode` is still null, and dereferencing
                // it there threw on every evaluation.
                text: {
                    if (root.mode !== null && !LauncherService.modeReady)
                        return root.mode.name + " is not available yet";

                    // A mode with its own explanation: waiting for input,
                    // nothing to offer, or data that is not installed
                    if (LauncherService.emptyReason !== "")
                        return LauncherService.emptyReason;

                    return LauncherService.query === ""
                        ? "Nothing here"
                        : "No matches for “" + LauncherService.query + "”";
                }

                font.pixelSize: 12
                color: Qt.alpha(Config.foregroundColor, 0.4)
            }
        }
    }

    // Scroll position, when there is more than one window of results. A rail
    // rather than a scrollbar: it is never dragged, it only answers "how far
    // down this list am I".
    Rectangle {
        visible: LauncherService.scrollable

        anchors.right: parent.right
        anchors.rightMargin: 1
        width: 2
        radius: 1
        color: Qt.alpha(Config.foregroundColor, 0.25)

        readonly property real fraction: Config.launcherMaxRows / Math.max(1, LauncherService.count)
        readonly property real progress: LauncherService.count > Config.launcherMaxRows
            ? LauncherService.windowStart / (LauncherService.count - Config.launcherMaxRows)
            : 0

        height: Math.max(16, root.listHeight * fraction)
        y: list.y + (root.listHeight - height) * progress

        Behavior on y {
            NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }

    // ---- keys -----------------------------------------------------------
    //
    // The launcher owns these because it owns the keyboard: the island's own
    // handler never sees them while the field has focus. Up/Down in particular
    // mean something different here than anywhere else in the island — they
    // move the selection rather than cycling views, which is why the island's
    // cycle is also guarded in IslandService.cycle().
    function handleKey(event) {
        switch (event.key) {
        case Qt.Key_Escape:
            // Escape closes the island outright, from any mode and with
            // anything typed. It is the same key everywhere in the island —
            // the launcher does not get its own quieter version of it, which
            // is what Escape-as-back was: four modes deep meant four presses
            // to leave, and the key that means "get me out of here" should
            // not need repeating.
            IslandService.hide();
            break;

        case Qt.Key_Return:
        case Qt.Key_Enter:
            IslandService.interact();
            // Shift picks the row's second action, which in shell mode runs
            // the command in a terminal instead of detached. Everywhere else
            // it falls through to the primary action rather than doing
            // nothing, so the modifier never feels broken.
            if (event.modifiers & Qt.ShiftModifier)
                LauncherService.activateSecondary();
            else
                LauncherService.activate();
            break;

        case Qt.Key_Up:
            IslandService.interact();
            LauncherService.moveSelection(-1);
            break;

        case Qt.Key_Down:
            IslandService.interact();
            LauncherService.moveSelection(1);
            break;

        case Qt.Key_Tab:
            IslandService.interact();
            LauncherService.cycleMode(1);
            break;

        case Qt.Key_Backtab:
            IslandService.interact();
            LauncherService.cycleMode(-1);
            break;

        case Qt.Key_Backspace:
            // Only on an empty field. With anything typed it is an ordinary
            // backspace and must fall through to the TextInput unaccepted —
            // deleting a character is what the key means while there are
            // characters to delete.
            if (input.text !== "")
                return;

            // On an empty field it is the island's back key, and it goes
            // through IslandService.back() rather than straight to
            // LauncherService.goBack() so the launcher walks the same stack as
            // everything else: out through the mode trail, then out of the
            // launcher, then — if the launcher is what put the island on
            // screen — off screen. It used to stop dead at the launcher's own
            // root, which left this the one surface Backspace could not leave.
            IslandService.interact();
            if (!IslandService.back())
                IslandService.hide();
            break;

        default:
            return;
        }

        event.accepted = true;
    }
}
