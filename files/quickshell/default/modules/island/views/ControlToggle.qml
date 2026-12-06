import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One tile in the control centre's toggle grid: a round icon button, then the
// control's name with a one-line status under it.
//
// The tile carries a dim capsule surface of its own, and the whole row is the
// click target rather than just the circle — a name and a status line that
// read as part of the control but cannot be clicked are a smaller target than
// the control looks like, and the surface is what says how big that target is.
//
// It owns no state: `active` and `status` are bound to services by the caller
// and the click calls out.
Item {
    id: root

    property string icon: ""

    // The glyph the icon switches to while the toggle is off. Wi-Fi and
    // Bluetooth both publish a crossed-out variant, so "off" is legible from
    // the glyph and not only from the circle's fill.
    property string offIcon: ""

    property string label: ""

    // The one-line status under the name: a connected SSID, "2 devices",
    // "Muted", "Off". Short by construction — it is one line and it elides.
    property string status: ""

    property bool active: false

    // The accent an active tile wears. Defaults to the island's monochrome
    // active styling (a white circle with a black glyph); airplane mode passes
    // the warning colour, because it is a mode that switches other things off
    // and that is worth distinguishing from a radio simply being on.
    property color activeColor: Config.foregroundColor

    // ---- the tile's two signals ------------------------------------------
    //
    // `clicked` is the input *event*: the MouseArea below reports one, and the
    // keyboard ring makes one by calling it on this root (which is what
    // IslandModule.primaryAction does with a target carrying the signal).
    // `activated` is the *action*, and the caller handles that one.
    //
    // They are separate because a tile with no hardware behind it has to
    // swallow a keyboard activation the same way its hidden MouseArea already
    // swallows a pointer click — and swallowing is the right answer rather
    // than opting the tile out of the ring, which was the first attempt: both
    // input placeholders live on the grid's last page, so with them skipped
    // that page held nothing reachable and the keyboard could page once and no
    // further. A tile is also the one control in this panel that can *say* why
    // it cannot be used ("No backend yet", "Unavailable", "Not logged in"),
    // which is worth being able to read with the keyboard.
    signal clicked()
    signal activated()

    onClicked: {
        if (!root.interactive)
            return;

        IslandService.interact();
        root.activated();
    }

    implicitHeight: Config.controlTileHeight

    // Whether the tile can be acted on. False when the hardware is absent —
    // the tile stays, because it holds the grid's shape and is the clearest
    // place to say that a radio is missing, but nothing it is given does
    // anything: the pointer cannot reach it at all, and the keyboard reaches
    // it and is swallowed (see the signals above).
    property bool interactive: true

    // The whole tile is the keyboard target, not the circle inside it: this
    // root carries `clicked`, so IslandModule.collectKeyboardItems stops here
    // and skips the children — which is what makes the ring outline the row
    // the pointer would click rather than just its icon.
    //
    // And it declares the corner the row actually wears, which is now a full
    // radius. The ring's own guess would be half the shorter side, which is
    // the same number here — it is declared anyway so the ring keeps tracing
    // the tile if the tile's corner ever stops being a capsule (see
    // IslandModule.selectionRing).
    readonly property real keyboardRadius: root.height / 2

    readonly property string glyph:
        !root.active && root.offIcon !== "" ? root.offIcon : root.icon

    // The circle. Solid accent while active, a dim tint while off — the same
    // treatment ToggleButton gives the island's other toggles, at the larger
    // size this grid uses.
    Rectangle {
        id: circle

        // Inset by `controlTileInset` and centred vertically, which is what
        // makes it concentric with the capsule's rounded end: that inset plus
        // half the circle is exactly half the tile's height, i.e. the
        // capsule's own radius. See the note in Config — the inset is derived
        // from these two sizes so it cannot drift out of step with them.
        anchors.left: parent.left
        anchors.leftMargin: Config.controlTileInset
        anchors.verticalCenter: parent.verticalCenter

        width: Config.controlTileIconSize
        height: Config.controlTileIconSize
        radius: width / 2

        color: root.active ? root.activeColor : Qt.alpha(Config.foregroundColor, 0.15)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }

        // Press feedback shrinks the circle, like every other button in the
        // island. Only the circle: shrinking the text with it would make the
        // whole row twitch.
        scale: area.pressed ? 0.88 : 1

        Behavior on scale {
            NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
        }

        Loader {
            anchors.centerIn: parent

            // See the Icon note in ControlSlider: an Icon with an empty name
            // resolves `icons/.svg` and logs a failure, whether or not it is
            // visible, so it is loaded rather than hidden.
            active: root.glyph !== ""

            sourceComponent: Component {
                Icon {
                    name: root.glyph
                    size: Config.controlTileGlyphSize
                    color: root.active ? Config.backgroundColor : Config.foregroundColor

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }
                }
            }
        }
    }

    Column {
        anchors.left: circle.right
        anchors.leftMargin: Config.controlTileTextGap
        anchors.right: parent.right
        // Kept off the capsule's rounded end, so a long SSID elides before it
        // reaches the curve rather than appearing to run out of the tile
        anchors.rightMargin: Config.controlTileInset
        anchors.verticalCenter: parent.verticalCenter

        spacing: 1

        Text {
            width: parent.width

            text: root.label
            font.pixelSize: 12
            color: Config.foregroundColor
            elide: Text.ElideRight
        }

        Text {
            width: parent.width

            // One line, always. A status that wrapped would change the tile's
            // height and so the panel's, which is a layout moving because a
            // device name got longer.
            text: root.status
            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.55)
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // Covers the whole tile, declared last so it is above both the circle and
    // the text. Hover and press are brightness steps on the tile's own
    // surface, like the launcher's and the menu's rows: the grid stays
    // monochrome and the step says which tile the click will land on.
    MouseArea {
        id: area

        anchors.fill: parent

        // A tile with no hardware behind it takes no input and is not in the
        // keyboard ring. `visible` rather than `enabled`, for the reason given
        // in ControlSlider: a disabled MouseArea is not reliably out of the
        // input path (DI-008), and the ring walks on `visible` anyway.
        visible: root.interactive

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        // Straight to the tile's own `clicked`, which is where the interactive
        // test and `interact()` live — so a pointer click and the keyboard
        // ring's activation run exactly the same path
        onClicked: root.clicked()
    }

    // The tile's own surface, behind everything. Declared after the MouseArea
    // so it can read it, and given a negative z so it still draws underneath
    // the content — a rounded rectangle over the text would hide it.
    //
    // A full radius, so the surface is a capsule whose rounded end is
    // concentric with the circle sitting in it rather than a rounded box with
    // a circle floating near one corner.
    //
    // It is deliberately *dimmer than the circle it holds* (0.15 when that
    // circle is off). Both are translucent white over the panel, so the
    // circle's own fill composites on top of this one and lands near 0.21
    // against a 0.07 ground — the circle still reads as sitting on the tile
    // rather than dissolving into it. Matching the two would have made an off
    // tile one flat capsule with a glyph floating in it.
    //
    // Hover and press are steps up from that same ground, so the tile's
    // resting state and its feedback are one scale rather than a tint
    // appearing out of nothing.
    Rectangle {
        anchors.fill: parent

        z: -1
        radius: height / 2
        color: area.pressed ? Qt.alpha(Config.foregroundColor, 0.16)
             : area.containsMouse ? Qt.alpha(Config.foregroundColor, 0.12)
             : Qt.alpha(Config.foregroundColor, 0.07)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }
}
