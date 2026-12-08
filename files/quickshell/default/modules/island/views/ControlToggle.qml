import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One setting on a control centre page: a round icon button, then the control's
// name with a one-line status under it.
//
// **A tile is a setting, and that is the whole of what distinguishes it from the
// rows on the Tools page.** A setting is something you come back to read and
// leave set — which SSID, which profile, how warm the night light is, why
// Tailscale cannot be clicked — and an action is something you ask for once. The
// two have separate shapes and separate pages for exactly that reason.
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

    // ---- the tile's signals ----------------------------------------------
    //
    // `clicked` and `rightClicked` are the input *events*: the MouseArea below
    // reports them, and the keyboard ring makes them by calling them on this
    // root (`primaryAction` and `secondaryAction` in IslandModule, which is
    // what gives every tile Shift+Enter for free). `activated` and `options`
    // are the *actions*, and the caller handles those.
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

    // The tile's second action, if it has one: the level behind it (`hasMore`).
    //
    // Three ways in, and the first of them is new: **the chevron is a target**,
    // not only a sign that a right click would do something. A right click
    // anywhere on the tile still works — it is the gesture this panel already
    // uses for "the settings belonging to this control", the same one that opens
    // a slider's device list — and Shift+Enter is the keyboard's half of it.
    //
    // The chevron had to become clickable for the panel's vocabulary to mean
    // anything. "A chevron means there is a level behind this" is only useful if
    // pointing at one goes there; while the only route was a hidden right click,
    // the mark was a riddle rather than an affordance, and two of this panel's
    // controls had their whole second half behind it.
    signal rightClicked()
    signal options()

    onClicked: {
        if (!root.interactive)
            return;

        IslandService.interact();
        root.activated();
    }

    onRightClicked: {
        if (!root.interactive)
            return;

        IslandService.interact();
        root.options();
    }

    implicitHeight: Config.controlTileHeight

    // Whether there is a level behind the tile. Draws a chevron at its trailing
    // edge — the same glyph a menu row with a submenu wears, for the same reason
    // — and turns it down while that level is open, so the tile says both "there
    // is more here" and "it is showing".
    //
    // Three tiles declare it: the power profile and the theme, each of which the
    // body cycles and the chevron names all three of, and Input devices, which
    // has no action of its own and so opens its level from either half.
    property bool hasMore: false

    // Whether this tile's level is the one the panel has open. The tile holds
    // its hover tint while it is, so a group that has taken the whole surface
    // still reads as having come from here when you return to the page.
    property bool expanded: false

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

    // The "there is more behind this" chevron, in the capsule's trailing end.
    //
    // Pointing right while the options are closed and down while they are open,
    // which is a disclosure arrow's own vocabulary — and the same glyph the icon
    // menu puts on a row with a submenu, rotated the same way. The source svg
    // points left, so 180 is right and 270 is down.
    //
    // **Centred in the tile**, and the text column reserves its width — which is
    // a reversal, and what it cost is worth writing down because it was paid in
    // one label.
    //
    // It used to sit level with the *status* line, with only that line narrowed
    // for it, on the grounds that the label is the control's identity and must
    // not elide. What that bought was a mark visibly below the tile's middle: a
    // 48px capsule with a centred circle at one end and a glyph two thirds of
    // the way down the other reads as bottom-aligned, because it is.
    //
    // So the chevron is centred and the *column* is narrowed, both lines
    // together — which also fixes an older asymmetry where the status line was
    // 21px shorter than the label above it for no reason the eye could see.
    //
    // The arithmetic, measured rather than assumed, because the number written
    // down here before was wrong by 12px: a tile is **156** wide (`islandDebug
    // ring` reports `ControlToggle w=156` — the panel's padding belongs to the
    // slot, so the grid gets the view's full `controlWidth`, not that less two
    // paddings). A tile's text column is therefore 99px, and 81 with the
    // chevron's column reserved. Re-measured against that at 12px, exactly one
    // label did not fit: "Record screen" at 85.1, which is "Record" now — its
    // glyph and its tooltip carry the rest. Everything else clears it, by 2.6px
    // ("Record audio", 78.4) to 52 ("Wi-Fi"). "Input devices" (80.5) cleared it
    // by half a pixel, which is not a margin, so that tile is "Inputs".
    //
    // Nothing without a chevron changed: the reserve is conditional on
    // `hasMore`, so "Do not disturb" at 85.8 keeps the full 99.
    Icon {
        id: chevron

        anchors.right: parent.right
        anchors.rightMargin: Config.controlTileInset
        anchors.verticalCenter: parent.verticalCenter

        visible: root.hasMore
        name: "tray-chevron"
        size: Config.controlTileChevronSize
        rotation: root.expanded ? 270 : 180
        color: Config.foregroundColor
        opacity: root.expanded ? 0.9 : 0.45

        Behavior on rotation {
            NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
        }

        Behavior on opacity {
            NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }

    Column {
        id: tileText

        anchors.left: circle.right
        anchors.leftMargin: Config.controlTileTextGap
        anchors.right: parent.right

        // Kept off the capsule's rounded end, so a long SSID elides before it
        // reaches the curve rather than appearing to run out of the tile — and
        // clear of the chevron when there is one, which is what centring the
        // chevron costs (see the note on it above).
        anchors.rightMargin: Config.controlTileInset
            + (root.hasMore
                ? Config.controlTileChevronSize + Config.controlTileChevronGap : 0)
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

    // Covers the whole tile, declared after the circle and the text so it is
    // above both. Hover and press are brightness steps on the tile's own
    // surface, like the launcher's and the menu's rows: the page stays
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
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // Straight to the tile's own signals, which is where the interactive
        // test and `interact()` live — so a pointer click and the keyboard
        // ring's activation run exactly the same path. The ring calls
        // `clicked()` with no argument, which is why the button is read off the
        // event rather than from a separate handler.
        onClicked: mouse => {
            if (mouse && mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }

    // The chevron's own target, over the tile's.
    //
    // A square around the glyph rather than the full-height trailing column a
    // tool row gets, and the difference is forced by the width: the chevron sits
    // level with the *status* line rather than with the tile (see the note on it
    // above — the label is the control's identity and must not elide for it), and
    // a legible full-height column would take 30 of the ~80px a tile has for
    // text, which "Power saver" does not survive.
    //
    // `controlTileChevronHit` square is the smallest comfortable target, and it
    // is entirely inside the tile — so a near miss works the tile instead, which
    // is the right failure: you were aiming at this control either way. Declared
    // after the tile's own area so it is the one above where they overlap.
    MouseArea {
        anchors.centerIn: chevron

        visible: root.hasMore && root.interactive
        width: Config.controlTileChevronHit
        height: Config.controlTileChevronHit

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        // Straight to the tile's own signal, where the interactive test and
        // `interact()` live, so the chevron, the right click and Shift+Enter all
        // run one path
        onClicked: root.rightClicked()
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
        // A tile whose options are expanded holds the hover step, so the strip
        // under the grid reads as belonging to it
        color: area.pressed ? Qt.alpha(Config.foregroundColor, 0.16)
             : area.containsMouse || root.expanded
                ? Qt.alpha(Config.foregroundColor, 0.12)
             : Qt.alpha(Config.foregroundColor, 0.07)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }
}
