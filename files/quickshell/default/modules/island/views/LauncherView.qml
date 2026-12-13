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

    // The rows on screen, which is nothing at all while the entry panel is
    // up: the model is gated rather than the positioner's visibility, so the
    // rows under the panel are not merely hidden but absent — eight
    // LauncherRows behind a page of text would still be asking the icon set
    // for artwork and still taking the hover that selects them.
    readonly property var rows: root.entryOpen ? [] : LauncherService.visibleResults

    // Whether this mode lays its results out as a grid rather than a list. The
    // service decides it, by publishing a column count — see its note on why
    // the grid is a layout and not a second kind of result.
    readonly property bool grid: LauncherService.columns > 1

    // Derived rather than fixed, so a grid fills the launcher's width exactly
    // however many columns it has. Height follows the mode's aspect: square
    // for emoji, 16:9 for wallpapers.
    readonly property real cellWidth: root.width / LauncherService.columns
    readonly property real cellHeight: root.cellWidth / LauncherService.cellAspect

    // Whether the dictionary's entry panel is up in place of the list: a page
    // of prose instead of rows, which is the one thing in the launcher that
    // is neither (LauncherService.entryOpen).
    readonly property bool entryOpen: LauncherService.entryOpen

    // One row's worth of message stands in for an empty list, so entering a
    // mode that has nothing to show still looks like the launcher rather than
    // collapsing to a bare input
    readonly property bool showEmpty: !root.entryOpen && LauncherService.count === 0

    // How many lines of results are on screen: rows in a list, grid lines in a
    // grid, where the last one is usually part-full
    readonly property int visibleLines:
        Math.ceil(root.visibleCount / LauncherService.columns)

    // The entry panel is as tall as its text, up to the full height the
    // island has already reserved for eight rows — so a one-sense entry is a
    // small panel and a twenty-sense one scrolls, and neither resizes the
    // Wayland surface (DI-003).
    readonly property real listHeight: root.entryOpen
        ? Math.min(Config.launcherEntryHeight, entryPanel.contentHeight)
        : root.showEmpty
            ? Config.launcherRowHeight
            : root.grid
                ? root.visibleLines * root.cellHeight
                : root.visibleLines * Config.launcherRowHeight
                    + Math.max(0, root.visibleLines - 1) * Config.launcherRowSpacing

    // ---- width ----------------------------------------------------------
    //
    // Fixed, and the same in every mode. The view used to measure its visible
    // rows with FontMetrics and grow between a minimum and a maximum, which
    // made the panel's width a function of the longest row on screen: entering
    // a mode changed it, and so did a query narrowing to a shorter app name,
    // so the surface moved sideways while you were reading it.
    //
    // Config.launcherWidth is what that measurement already came to for the
    // mode list — the widest thing there is a mode's hint, comfortably under
    // the old minimum — so pinning to it keeps the shape the mode list had and
    // hands every mode the same one.
    //
    // Rows elide, which is what makes one width enough for a long app name.
    implicitWidth: Config.launcherWidth - root.horizontalPadding * 2

    implicitHeight: Config.launcherInputHeight + Config.launcherListGap + root.listHeight

    width: root.implicitWidth
    height: root.implicitHeight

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
    // space: without this they fall through to the island's handler below the
    // pill, which is how most of the notification centre used to close the
    // island (DI-036). Same guard StatusView uses.
    //
    // It swallows the click and does nothing with it, deliberately. The
    // background briefly performed back on left click and close on right
    // click; both gestures moved to the dim backdrop (which now uses left to
    // close and right to go back), because this surface is the one you are
    // typing into and a near-miss beside a row must not throw away the query.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
    }

    // Scrolling moves the selection through the list. It also has to *consume*
    // the wheel: the island's own handler sits below the pill and reads any
    // wheel event it is left as a view cycle, which would scroll the launcher
    // away mid-query. `Qt.NoButton` keeps this to wheel only, so row clicks
    // still reach the rows above it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton

        // One result per notch, or per `scrollStepPixels` of touchpad travel.
        // Moving the selection once per wheel *event* is right for a wheel and
        // unusable on a touchpad: one swipe is dozens of small pixel deltas,
        // so it ran to the end of the results and the window went with it.
        onWheel: wheel => stepper.take(wheel)

        WheelStepper {
            id: stepper

            onStepped: direction => {
                IslandService.interact();

                // The entry panel scrolls itself: it is a Flickable, and it
                // takes the wheel before this ever sees it. This guard is for
                // the panel short enough not to need scrolling, where the
                // wheel falls through — and moving a selection nothing can
                // see is not what the gesture looks like it is doing.
                if (root.entryOpen)
                    return;

                LauncherService.moveSelection(direction);
            }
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
            anchors.right: trailing.left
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
            // service consumes a leading "/" and keeps the rest, and the field
            // has to follow.
            //
            // It cannot be a `text:` binding, because typing would break it,
            // and it cannot rely on the service's change signal alone: typing
            // "/" into an empty field leaves the query "" either side of the
            // call, so there is no change to react to — yet the "/" still has
            // to come out of the field.
            onTextEdited: {
                LauncherService.setQuery(input.text);

                if (input.text !== LauncherService.query)
                    input.text = LauncherService.query;
            }

            Connections {
                target: LauncherService

                // Programmatic changes: a mode cycle, Backspace leaving a
                // mode, the reset on open, a line put back from a mode's
                // history.
                //
                // The caret goes to the end rather than wherever it was. That
                // is what the history rows need — a past command arrives to be
                // edited, and editing it starts at the end — and it is already
                // right for the other three, which all shorten the field or
                // empty it.
                function onQueryChanged() {
                    if (input.text === LauncherService.query)
                        return;

                    input.text = LauncherService.query;
                    input.cursorPosition = input.text.length;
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

        // The input row's right-hand end: what the mode has to say about its
        // results as a whole, and the one action that belongs to a whole mode
        // rather than to a row.
        Row {
            id: trailing

            anchors.right: parent.right
            // Held off the edge: the view's own padding is tuned to nest the
            // indicator circle in the corner, which is tighter than a line of
            // text wants to sit
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter

            spacing: 6

            // Throw away the whole clipboard history.
            //
            // Up here rather than in the list because it is the one control
            // that acts on the mode instead of on a row — there is no clip it
            // belongs to — and it only exists in the mode it means something
            // in.
            //
            // Held rather than clicked, which is why it is a
            // HoldToConfirmButton and not an IconButton: there are hundreds of
            // clips behind it and clipcat has no undo. The shell already had
            // the control for exactly this shape of decision, and it is
            // already a circle.
            HoldToConfirmButton {
                anchors.verticalCenter: parent.verticalCenter

                visible: LauncherService.mode === "clipboard"
                    && ClipboardService.history.length > 0
                width: 20
                height: 20
                icon: "trash-2"
                iconSize: 12

                onPressStarted: IslandService.interact()
                onHeld: {
                    IslandService.interact();
                    ClipboardService.clear();
                }
            }

            // Pick a wallpaper at random.
            //
            // Up here for the same reason the clear button is: it acts on the
            // mode rather than on any one tile, so there is no tile it belongs
            // to. A plain click, unlike that one — picking a wallpaper is
            // cheap and the next click undoes it.
            IconButton {
                anchors.verticalCenter: parent.verticalCenter

                visible: LauncherService.mode === "wallpaper"
                    && WallpaperService.entries.length > 1
                width: 20
                height: 20
                icon: "shuffle"
                iconSize: 12
                buttonColor: Qt.alpha(Config.foregroundColor, 0.16)
                hoverColor: Qt.alpha(Config.foregroundColor, 0.3)

                onClicked: {
                    IslandService.interact();
                    WallpaperService.pickRandom();
                }
            }

            Text {
                id: counter

                anchors.verticalCenter: parent.verticalCenter

                // In a grid the count is the thing you can already see and the
                // name is the thing you cannot: nineteen hundred faces look
                // alike at 26px, so this says which one the selection is on
                // instead of how many there are. A fixed width there, so
                // arrowing around the grid does not resize the field beside
                // it on every step.
                readonly property var picked: LauncherService.namesSelection
                    ? (LauncherService.results[LauncherService.selectedIndex] ?? null)
                    : null

                // While the entry panel is up there are no rows to count, and
                // the number worth having is how many meanings are on the
                // page under it. The panel's own heading says which word and
                // which part of speech, so this does not repeat them.
                readonly property int senses: LauncherService.entrySenses.length

                visible: counter.text !== ""
                text: root.entryOpen
                    ? (counter.senses === 1 ? "1 sense" : counter.senses + " senses")
                    : counter.picked !== null
                        ? String(counter.picked.label ?? "")
                        : LauncherService.count > 0 ? String(LauncherService.count) : ""

                width: LauncherService.namesSelection ? 130 : counter.implicitWidth
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                font.pixelSize: 10
                color: Qt.alpha(Config.foregroundColor, 0.4)
            }
        }
    }

    // ---- the results ----------------------------------------------------
    //
    // A list or a grid, and never both: `LauncherService.columns` is what
    // chooses, and the two share the window, the selection and the result
    // objects. `list` is the anchor the empty state and the scroll rail hang
    // off in either case, which is why the grid lives inside it rather than
    // beside it.
    Item {
        id: list

        anchors.top: inputRow.bottom
        anchors.topMargin: Config.launcherListGap
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.listHeight

        // Neither positioner is gated on `visible`, and that is load-bearing
        // rather than an oversight: a Positioner does not lay out children it
        // gains while it is itself invisible, and a mode change fills the
        // model and flips the visibility in the same frame. Measured — every
        // cell in the grid sat at (0, 0), correctly sized and stacked.
        //
        // Gating the *model* instead means the inactive layout has no children
        // at all, which costs nothing: an empty positioner has no size and
        // nothing to draw.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.launcherRowSpacing

            Repeater {
                // Built only for the layout in use, so entering a grid mode
                // does not leave eight LauncherRows alive behind it asking the
                // icon set for artwork they will never draw
                model: root.grid ? [] : root.rows

                LauncherRow {
                    required property var modelData
                    required property int index

                    width: list.width
                    item: modelData
                    // The window's offset, so the row knows its place in the
                    // whole result list rather than in the eight on screen —
                    // the selection is an index into the former
                    rowIndex: LauncherService.windowStart + index
                }
            }
        }

        // The grid, placed by arithmetic rather than by a positioner.
        //
        // Both `Grid` and a Column of Rows were tried first and neither lays
        // out here: every cell was created correctly sized and left at (0, 0),
        // stacked — measured through islandDebug, which is the only reason it
        // was caught, because a stack of 48 emoji looks like one emoji. The
        // Column of Rows got the cells placed within each line and then left
        // all six lines at y=0.
        //
        // A cell's place is `index % columns` across and `index / columns`
        // down, which is all a fixed-size grid needs. There is nothing to
        // negotiate and nothing that can decline to run, and it drops the
        // nested Repeater the line-based version needed to carry an offset
        // into each row.
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            height: parent.height

            Repeater {
                model: root.grid ? root.rows : []

                LauncherCell {
                    required property var modelData
                    required property int index

                    x: (index % LauncherService.columns) * root.cellWidth
                    y: Math.floor(index / LauncherService.columns) * root.cellHeight
                    width: root.cellWidth
                    height: root.cellHeight

                    item: modelData
                    // The window's offset, so the cell knows its place in the
                    // whole result list rather than in the page on screen —
                    // the selection is an index into the former
                    rowIndex: LauncherService.windowStart + index
                }
            }
        }
    }

    // ---- the dictionary's entry panel -----------------------------------
    //
    // Every sense of one word in one part of speech, as a page of prose that
    // scrolls. The one surface in the launcher that is neither a list nor a
    // grid, and the reason the dictionary's rows can stay 40px: the list
    // answers *which* meaning, this answers what it is, and the two are not
    // the same size (see LauncherService.matchDictionary).
    //
    // A Flickable rather than a taller list, so the amount of text is not
    // bounded by what fits: WordNet has twenty-seven senses of "good", and
    // each one carries usage examples that are often longer than the gloss.
    // It takes the wheel itself, which is also what keeps the wheel from
    // moving a selection nobody can see.
    //
    // Declared after the list so it is on top of it, and the list's rows are
    // gone from the model while it is up rather than merely covered — see
    // `rows`.
    Flickable {
        id: entryPanel

        anchors.top: inputRow.bottom
        anchors.topMargin: Config.launcherListGap
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.listHeight

        visible: root.entryOpen
        interactive: root.entryOpen
        clip: true
        contentWidth: entryPanel.width
        // The padding is part of the content rather than the Flickable's own
        // margins, deliberately: with margins, `contentY` runs from
        // -topMargin and every clamp on it (scrollEntry, the rail) would have
        // to carry that offset. Inside the content, 0 is still the top.
        contentHeight: entryColumn.implicitHeight + Config.launcherEntryPadding * 2
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        // Back to the top when the page changes. A new entry opened at the
        // scroll position of the last one would start you in the middle of a
        // word you have not read a line of.
        Connections {
            target: LauncherService

            function onEntryWordChanged() { entryPanel.contentY = 0; }
            function onEntryPosChanged() { entryPanel.contentY = 0; }
        }

        Column {
            id: entryColumn

            x: Config.launcherEntryPadding
            y: Config.launcherEntryPadding
            width: entryPanel.width - Config.launcherEntryPadding * 2
            spacing: Config.launcherEntrySpacing

            // The heading: the word as WordNet has it, and which of its parts
            // of speech this page is. The field above still holds what was
            // typed — which may be an inflection WordNet resolved ("running"
            // answers under "run") — so the page says what it is actually
            // about rather than leaving the two to be assumed equal.
            Text {
                width: parent.width
                text: LauncherService.entryWord + "  ·  " + LauncherService.entryPos
                font.pixelSize: 13
                font.bold: true
                color: Config.foregroundColor
                elide: Text.ElideRight
            }

            Repeater {
                model: root.entryOpen ? LauncherService.entrySenses : []

                Column {
                    id: sense

                    required property var modelData
                    required property int index

                    width: entryColumn.width
                    spacing: 2

                    // The definition, numbered as a dictionary numbers its
                    // senses — WordNet's order is commonest first, so the
                    // numbers are information and not decoration.
                    Text {
                        width: sense.width
                        text: (sense.index + 1) + ".  " + sense.modelData.definition
                        wrapMode: Text.WordWrap
                        font.pixelSize: 13
                        color: Config.foregroundColor
                    }

                    // The usage examples, in WordNet's own quotes. Indented
                    // and dimmer: they belong to the definition above, and a
                    // reader skimming for the meaning should be able to skip
                    // them without reading them first.
                    Text {
                        x: Config.launcherEntryIndent
                        width: sense.width - Config.launcherEntryIndent
                        visible: text !== ""
                        text: sense.modelData.examples
                        wrapMode: Text.WordWrap
                        font.pixelSize: 12
                        font.italic: true
                        color: Qt.alpha(Config.foregroundColor, 0.55)
                    }

                    // The synonym set, which is what a WordNet sense actually
                    // is: the gloss defines a group of words, not just the one
                    // that was looked up. Dimmest of the three, because it is
                    // the line you read when the definition did not settle it.
                    Text {
                        x: Config.launcherEntryIndent
                        width: sense.width - Config.launcherEntryIndent
                        visible: text !== ""
                        text: sense.modelData.synonyms
                        wrapMode: Text.WordWrap
                        font.pixelSize: 10
                        color: Qt.alpha(Config.foregroundColor, 0.4)
                    }
                }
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
    // through this am I".
    Rectangle {
        id: rail

        // One rail for both things that scroll, because it answers the same
        // question about both: how far through this am I. The entry panel's
        // half is in pixels where the list's is in results — a page of prose
        // has no rows to count — and `list.y` serves for either, since the
        // panel sits exactly where the list does.
        readonly property bool panning:
            entryPanel.contentHeight > entryPanel.height

        visible: root.entryOpen ? rail.panning : LauncherService.scrollable

        anchors.right: parent.right
        anchors.rightMargin: 1
        width: 2
        radius: 1
        color: Qt.alpha(Config.foregroundColor, 0.25)

        // In units of results, not of lines, so the rail means the same thing
        // in a grid as in a list: how far through the whole set you are
        readonly property real fraction: root.entryOpen
            ? entryPanel.visibleArea.heightRatio
            : LauncherService.pageSize / Math.max(1, LauncherService.count)
        readonly property real progress: root.entryOpen
            ? (rail.panning
                ? entryPanel.contentY
                    / (entryPanel.contentHeight - entryPanel.height)
                : 0)
            : LauncherService.count > LauncherService.pageSize
                ? LauncherService.windowStart
                    / (LauncherService.count - LauncherService.pageSize)
                : 0

        height: Math.max(16, root.listHeight * rail.fraction)
        y: list.y + (root.listHeight - rail.height) * rail.progress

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
    // One step of the entry panel, clamped.
    //
    // The clamp is not belt and braces: `contentY` is only bounded when the
    // Flickable is *flicked*, so a key step past the end scrolls the page off
    // into empty space and leaves it there.
    function scrollEntry(pixels) {
        const limit = Math.max(0, entryPanel.contentHeight - entryPanel.height);

        entryPanel.contentY =
            Math.max(0, Math.min(limit, entryPanel.contentY + pixels));
    }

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
            // Shift picks the row's second action: shell runs the command in a
            // terminal instead of detached, emoji copies rather than types,
            // clipboard drops the clip. Everywhere else it falls through to
            // the primary action rather than doing nothing, so the modifier
            // never feels broken.
            if (event.modifiers & Qt.ShiftModifier)
                LauncherService.activateSecondary();
            else
                LauncherService.activate();
            break;

        // The rest of right click's keyboard parity, which the island's ring
        // already answers to everywhere else (IslandModule.secondaryAction):
        // the context-menu key, and Shift+F10 for the keyboards that have no
        // such key. Shift+Space is deliberately *not* here — in a surface you
        // are typing into, Space types.
        case Qt.Key_Menu:
        case Qt.Key_MenuKB:
        case Qt.Key_MenuPB:
            IslandService.interact();
            LauncherService.activateSecondary();
            break;

        case Qt.Key_F10:
            if (!(event.modifiers & Qt.ShiftModifier))
                return;

            IslandService.interact();
            LauncherService.activateSecondary();
            break;

        // Up and Down move by a line, which in a grid is a whole row of
        // columns — so the selection travels straight up and down the grid
        // instead of crawling through it one cell at a time.
        case Qt.Key_Up:
            IslandService.interact();

            // In the entry panel the arrows scroll the page. There is no
            // selection in a page of prose, so there is nothing else they
            // could mean there.
            if (root.entryOpen) {
                root.scrollEntry(-Config.launcherEntryStep);
                break;
            }

            LauncherService.moveSelection(-LauncherService.columns);
            break;

        case Qt.Key_Down:
            IslandService.interact();

            if (root.entryOpen) {
                root.scrollEntry(Config.launcherEntryStep);
                break;
            }

            LauncherService.moveSelection(LauncherService.columns);
            break;

        // A whole page and the two ends, in a grid only.
        //
        // The emoji grid is the one place with thousands of results behind
        // the window, and scrolling it a line at a time is not browsing — it
        // is holding the key down. These move by the visible page and to the
        // ends without taking anything away from text editing in the list
        // modes, where the same keys still reach the caret.
        case Qt.Key_PageDown:
            if (!root.grid && !root.entryOpen)
                return;

            IslandService.interact();

            if (root.entryOpen) {
                root.scrollEntry(entryPanel.height);
                break;
            }

            LauncherService.page(1);
            break;

        case Qt.Key_PageUp:
            if (!root.grid && !root.entryOpen)
                return;

            IslandService.interact();

            if (root.entryOpen) {
                root.scrollEntry(-entryPanel.height);
                break;
            }

            LauncherService.page(-1);
            break;

        case Qt.Key_Home:
            if (!root.grid)
                return;

            IslandService.interact();
            LauncherService.select(0);
            break;

        case Qt.Key_End:
            if (!root.grid)
                return;

            IslandService.interact();
            LauncherService.select(LauncherService.count - 1);
            break;

        // Left and Right step one cell, in a grid only.
        //
        // In every list mode they must stay unhandled and fall through to the
        // TextInput, where they move the caret — a launcher whose arrow keys
        // cannot walk back into a typo is worse than one without grid
        // navigation. The emoji mode gives them up on purpose: it is the one
        // mode where a horizontal step means something on screen, and you
        // search it by typing a word and then looking, not by editing.
        case Qt.Key_Left:
            if (!root.grid)
                return;

            IslandService.interact();
            LauncherService.moveSelection(-1);
            break;

        case Qt.Key_Right:
            if (!root.grid)
                return;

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
