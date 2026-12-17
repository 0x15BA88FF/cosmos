// The card Repeater's delegate reads ids from this file — `root`, `grid`.
// Bound makes those captures explicit and checked at compile time rather than
// resolved through the creation context at runtime (DI-021), and every model
// property it reads is declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's eighth view: sticky notes.
//
// Two modes in one page, swapped in place like the alarms view: a **grid** of
// coloured cards, and an **editor** on one of them. A card shows the first few
// lines and nothing else — there is nothing to tick, no time to compare, no
// state but the colour — so the only gesture it has is "open me", and opening it
// is the only way to read or change it.
//
// **A grid and not a list**, which is the one decision worth defending: the task
// list one tab over is already a column of single lines with a check on each.
// A note is a block of text with no state, and drawn as a row the two pages
// would be the same page with different services behind them. Two columns of
// 66px cards is also roughly the shape of the thing being imitated.
//
// **No heading.** There was an "N notes" line across the top, and it went with
// the ones on the alarms and tasks pages: the grid is the count, and a sentence
// saying how many cards are below it costs a row of a 228px page to report what
// counting them answers faster.
//
// NotesService owns the notes and the file. This draws them, and the only state
// it keeps is the text in the field — even which note is open is the panel's,
// because the island resets the panel's position whenever it collapses (DI-016)
// and an editor whose "which note" lived here would have nowhere to be restored
// from. The text itself is written through on a short debounce and again on
// every route out, so the field holding it is not the field owning it.
Item {
    id: root

    // The note the editor is on, or null for the grid. Resolved from the id the
    // panel holds rather than from a local flag, so a note deleted out from
    // under the editor (by the IPC, say) closes it instead of leaving a page
    // bound to nothing.
    readonly property int openId: ClockPanelService.noteOpen
    readonly property var note: root.openId > 0
        ? NotesService.note(root.openId) : null

    readonly property bool editing: root.note !== null

    // Whether the editor holds the keyboard, forwarded up to the island through
    // ClockView — see IslandModule.keyboardActive.
    readonly property bool inputFocused: body.activeFocus

    // ---- opening and closing -------------------------------------------------
    //
    // A new note is a *real* note with a real id from the moment the plus is
    // pressed (see NotesService), so these two functions are the whole of "add"
    // and "open": there is no draft to seed and no commit to make.
    //
    // Published because the panel's bar presses them from outside
    // (ClockBarActions) — the plus and the tick up there are this page's, the
    // same way the alarms page's plus is.
    function beginAdd(): void {
        ClockPanelService.openNote(NotesService.add(NotesService.defaultColor));

        // The editor takes the keyboard, unlike the task input which waits to be
        // clicked: pressing plus here is "I am writing something", and there is
        // nothing else on the page to do. `callLater` because the editor is
        // still invisible on the frame the id lands, and an invisible item
        // cannot take focus — the same reason the alarm form defers its own.
        Qt.callLater(() => body.forceActiveFocus());
    }

    function open(noteId: int): void {
        ClockPanelService.openNote(noteId);
        Qt.callLater(() => body.forceActiveFocus());
    }

    function closeEditor(): void {
        body.focus = false;
        ClockPanelService.closeNote();
    }

    // Which note the field is currently holding the text of.
    //
    // A second copy of `openId`, one step behind it, and that lag is the whole
    // point: when the editor moves the field still holds the *previous* note's
    // text, and this is what says whose it was.
    property int editingId: 0

    // Everything that opens, moves or closes the editor ends at `openId`, so
    // this is the one place any of it is handled — the bar's tick, the island's
    // back gesture, a page change, the IPC, the panel closing. A second close
    // path is how an editor comes to save on one route out and not another.
    onOpenIdChanged: {
        // Write what the field holds for the note being left, and drop that
        // note if nothing was ever typed in it. The debounce below has at most
        // half a second of text that is not saved yet, and this is the only
        // other thing that ever writes it; `tidy` is what keeps a mis-pressed
        // plus from leaving litter in the grid.
        if (root.editingId !== 0 && root.editingId !== root.openId)
            root.flush(root.editingId);

        root.editingId = root.openId;

        // Seed the field, assigned rather than bound. A binding would be wrong
        // in both directions: `body.text` is what the user is typing, and one
        // from the service would overwrite it on every keystroke that got
        // saved.
        const item = root.openId > 0 ? NotesService.note(root.openId) : null;
        body.text = item !== null ? item.text : "";

        // Asked to open a note that does not exist. Close rather than draw a
        // page bound to nothing.
        if (root.openId > 0 && item === null)
            ClockPanelService.closeNote();
    }

    function flush(noteId: int): void {
        if (!NotesService.has(noteId))
            return;

        NotesService.setText(noteId, body.text);
        NotesService.tidy(noteId);
    }

    // The open note vanished under the editor — the bar's hold-to-delete, or
    // the IPC. `openId` has not moved, so the handler above cannot see it.
    onNoteChanged: {
        if (root.openId > 0 && root.note === null)
            ClockPanelService.closeNote();
    }

    // The page went off screen with the editor still open: paged away, or the
    // island hid and took the panel's position with it
    // (ClockPanelService.reset). Both are a close, and both reach the flush
    // through `openId` above.
    //
    // `visible` and not `IslandService.clockOpen`, because this has to catch
    // both and only one of them is the island: the pager sets `visible` on the
    // page that is showing, so it falls at the end of a slide away as well as
    // when the panel closes. (All the pages are visible *during* a slide, so
    // this cannot fire mid-gesture.)
    onVisibleChanged: {
        if (!root.visible && root.openId > 0)
            root.closeEditor();
    }

    // What the panel's wheel scrolls while this page is up: the grid, or the
    // editor's own text once one is open — a note can be longer than the page
    // and reading it is the other half of what the editor is for. ClockView
    // owns the arithmetic (see its `scrollList`).
    readonly property Flickable listFlick: root.editing ? scroll : flick

    // ---- the grid ----------------------------------------------------------

    Flickable {
        id: flick

        anchors.fill: parent

        visible: !root.editing
        contentHeight: grid.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000

        readonly property bool scrollable: flick.contentHeight > flick.height

        Grid {
            id: grid

            width: flick.width

            columns: Config.clockNoteColumns
            spacing: Config.clockNoteGap

            readonly property real cellWidth:
                (grid.width - Config.clockNoteGap * (grid.columns - 1))
                / grid.columns

            Repeater {
                model: NotesService.notes

                Rectangle {
                    id: card

                    required property var modelData

                    readonly property color accent:
                        NotesService.colorFor(card.modelData.color)

                    width: grid.cellWidth
                    height: Config.clockNoteHeight
                    radius: Config.clockNoteRadius

                    // The note's colour at a tenth, not at full strength: a grid
                    // of six saturated blocks in a 320px pill is the one thing
                    // that would make this panel louder than the island it is
                    // inside. The colour is an *index* here — which note is
                    // which — and the editor is where it is actually worn.
                    color: Qt.alpha(card.accent, area.containsMouse ? 0.26 : 0.14)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    // The one piece of the colour drawn at strength: a short
                    // bar down the leading edge, which is enough to tell six
                    // cards apart at a glance and is the shape a stack of notes
                    // has.
                    //
                    // **Inset, not flush.** It used to run the card's full
                    // height against its left edge, and a square-ended bar on a
                    // rounded card poked out of both corners — a flagpole
                    // stapled to the side rather than a mark on the note.
                    // Clipping would not fix it: `Rectangle.clip` is a
                    // rectangular scissor and knows nothing about `radius`. So
                    // the bar is a pill floating inside the padding, which is
                    // also what it looked like it was meant to be.
                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: Config.clockNotePadding
                        anchors.top: parent.top
                        anchors.topMargin: Config.clockNotePadding
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Config.clockNotePadding

                        width: 3
                        radius: width / 2
                        color: card.accent
                    }

                    Text {
                        anchors.fill: parent
                        anchors.margins: Config.clockNotePadding
                        anchors.leftMargin: Config.clockNotePadding + 10

                        // The first lines, elided at the bottom. An empty note
                        // exists for as long as its editor is open and says so
                        // rather than drawing a blank card — `tidy()` removes it
                        // on close, so this is only ever seen mid-write.
                        text: String(card.modelData.text).trim() === ""
                            ? "Empty note" : card.modelData.text
                        font.pixelSize: 11
                        font.italic: String(card.modelData.text).trim() === ""
                        color: Qt.alpha(Config.foregroundColor,
                            String(card.modelData.text).trim() === "" ? 0.35 : 0.85)
                        wrapMode: Text.Wrap
                        maximumLineCount: Config.clockNoteMaxLines
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: area

                        anchors.fill: parent

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        // The corner the card wears, so the keyboard ring traces
                        // it instead of guessing a capsule from a 144x66 box
                        // (see IslandModule.selectionRing)
                        property real keyboardRadius: Config.clockNoteRadius

                        // Takes no argument: the keyboard ring activates a
                        // MouseArea target by calling clicked(null), and a card
                        // does the same thing whichever input reached it
                        onClicked: {
                            IslandService.interact();
                            root.open(card.modelData.id);
                        }

                        Tooltip { text: "Open · " + NotesService.title(card.modelData.id) }
                    }
                }
            }
        }
    }

    // Nothing written down yet. One line where the cards would be, like every
    // other empty state in the island — a blank page reads as a view that failed
    // rather than one with nothing to say.
    Text {
        anchors.centerIn: parent

        visible: !root.editing && NotesService.count === 0
        text: "No notes yet"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }

    // ---- the editor ----------------------------------------------------------
    //
    // One field filling the page, in the note's own colour. No buttons: the
    // colour, the delete and the way out are all in the panel's bar, which is
    // where every page's actions are and which is what makes a 320px editor
    // possible at all.
    //
    // **Saved as you type, debounced.** A note has no commit — there is no form
    // to be valid and nothing to cancel back to — so the alternative would be
    // saving on every keystroke, which is a file write per character. The timer
    // below is what makes "it is just there afterwards" true without that.
    Rectangle {
        id: editor

        anchors.fill: parent

        visible: root.editing
        radius: Config.clockNoteRadius

        readonly property color accent: root.note !== null
            ? NotesService.colorFor(root.note.color) : Config.foregroundColor

        color: Qt.alpha(editor.accent, root.inputFocused ? 0.2 : 0.12)

        Behavior on color {
            ColorAnimation {
                duration: Config.durationQuick
                easing.type: Config.easingStandard
            }
        }

        // The card's mark, at the editor's scale — inset from the rounded
        // corners for the reason the card's is.
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Config.clockNotePadding
            anchors.top: parent.top
            anchors.topMargin: Config.clockNotePadding
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Config.clockNotePadding

            width: 3
            radius: width / 2
            color: editor.accent
        }

        Flickable {
            id: scroll

            anchors.fill: parent
            anchors.margins: Config.clockNotePadding + 2
            anchors.leftMargin: Config.clockNotePadding + 12

            contentWidth: body.width
            contentHeight: body.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickDeceleration: 4000

            // Keep the caret in sight as the note grows past the page. A
            // TextEdit inside a Flickable does not scroll itself, and a note
            // longer than the panel would otherwise be written off the bottom
            // edge.
            function reveal(): void {
                const r = body.cursorRectangle;

                if (r.y < scroll.contentY)
                    scroll.contentY = r.y;
                else if (r.y + r.height > scroll.contentY + scroll.height)
                    scroll.contentY = r.y + r.height - scroll.height;
            }

            TextEdit {
                id: body

                width: scroll.width

                font.pixelSize: 12
                color: Config.foregroundColor
                selectByMouse: true
                selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
                selectedTextColor: Config.backgroundColor
                wrapMode: TextEdit.Wrap

                // Enter is a *newline* here, which is the whole difference
                // between this and every other field in the island: a note is
                // several lines and the task input is one. Escape hands the
                // keyboard back to the island without closing the editor — the
                // same rule the task input and the alarm label follow, and
                // pressing it again then closes the panel as it always does.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        body.focus = false;
                        event.accepted = true;
                    }
                }

                onTextChanged: {
                    save.restart();
                    Qt.callLater(scroll.reveal);
                }

                onCursorRectangleChanged: Qt.callLater(scroll.reveal)

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top

                    visible: body.text === ""
                    text: "Write something"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                }
            }
        }

        // Half a second after the last keystroke, which is the span in which
        // "still typing" is true. Short enough that closing the island a moment
        // after writing still saves — and `closeEditor()` writes unconditionally
        // anyway, so the timer is an optimisation rather than the thing that
        // makes a note persist.
        Timer {
            id: save

            interval: 500
            repeat: false

            onTriggered: {
                if (root.note !== null)
                    NotesService.setText(root.openId, body.text);
            }
        }
    }
}
