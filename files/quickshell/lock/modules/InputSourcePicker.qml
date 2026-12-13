import QtQuick

import "../config"
import "../services"

// Which layout the password is about to be typed in, and how to change it.
//
// Always shown, even with one layout configured — on this screen the readout is
// the point. Every other surface in the session can afford to hide a
// single-entry input menu the way macOS does, because on those you can see what
// you type; here the field shows dots, so "which keymap is live" is information
// the screen cannot give back any other way.
//
// It becomes a *menu* only when there is something to choose: one layout gets
// the pill without a chevron and without a hit area, because a control that
// opens a list of one is a control that looks broken.
Item {
    id: root

    property bool open: false

    implicitWidth: pill.implicitWidth
    implicitHeight: Theme.barHeight

    BarMenu {
        id: menu

        // Guarded on `multiple` as well as on `open`, so the one-layout case
        // cannot be opened by anything that reaches past the pill's own hit
        // area — the keyboard dismissal in LockSurface, say.
        open: root.open && Keyboard.multiple
        minWidth: pill.implicitWidth

        Repeater {
            model: Keyboard.sources

            BarMenuRow {
                id: row

                required property int index
                required property var modelData

                width: menu.rowWidth

                // No icon: the layouts are a set of one kind of thing and the
                // same glyph on every row would be a column of the same mark
                // repeated. The pill above carries the keyboard, which is what
                // says what this list is of.
                label: String(row.modelData)
                current: row.index === Keyboard.activeIndex

                onTriggered: {
                    Keyboard.select(row.index);
                    root.open = false;
                }
            }
        }
    }

    BarPill {
        id: pill

        anchors.fill: parent

        // With one layout this is a label, and a label with a hover state is a
        // lie — `interactive` is what takes the cursor, the fill and the hit
        // area away together.
        interactive: Keyboard.multiple
        active: menu.open

        onClicked: root.open = !root.open

        Icon {
            anchors.verticalCenter: parent.verticalCenter

            name: "keyboard"
            color: Theme.mutedForeground
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter

            // An em dash until the first scan comes back, a frame or two in, so
            // the pill does not change width the moment it loads
            text: Keyboard.active !== "" ? Keyboard.active : "—"
            font.pixelSize: Theme.barTextSize
            color: Theme.mutedForeground
        }

        // Drawn rather than loaded, unlike the glyphs beside it. A 9x6 mark is
        // below the size an icon from a 24-unit grid survives being scaled to —
        // the set's chevron is a stroke across the full box, and at 9px wide it
        // comes out as a smudge. Two lines and a Canvas is the whole of it.
        Canvas {
            id: chevron

            anchors.verticalCenter: parent.verticalCenter

            visible: Keyboard.multiple
            width: visible ? 9 : 0
            height: 6

            // Points up while closed, because that is where the menu will
            // appear; it flips once the menu is open and the gesture on offer
            // is closing it again.
            rotation: menu.open ? 180 : 0

            Behavior on rotation {
                NumberAnimation {
                    duration: Theme.durationSmooth
                    easing.type: Theme.easingStandard
                }
            }

            onPaint: {
                const ctx = chevron.getContext("2d");
                ctx.reset();
                ctx.strokeStyle = Theme.mutedForeground;
                ctx.lineWidth = 1.4;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                ctx.moveTo(1, chevron.height - 1);
                ctx.lineTo(chevron.width / 2, 1);
                ctx.lineTo(chevron.width - 1, chevron.height - 1);
                ctx.stroke();
            }
        }
    }
}
