import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One action on the control centre's Tools page: a round glyph, the action's
// name with a line saying what it will do or is doing, and — when there is a
// level behind it — a chevron in its own column at the trailing end.
//
// **This is the shape that the six 28px circles in the panel's header became,
// and the argument for it is the one that made the settings tiles.** A circle
// can say that a glyph is lit. An action needs to say what it is called, what it
// is set to and whether it is running: "Fullscreen · 3s · mic", "Recording",
// "Not answering yet", "hyprpicker not installed". Six of those were indistinct
// monochrome circles whose only readout was a tooltip you had to go and hover,
// three of them with a second level behind a right click nothing advertised.
//
// Deliberately *not* a tile, and that is the distinction this panel is now built
// on: a tile is a setting, something you come back to read and leave set, and a
// row is an action, something you ask for once. At the panel's full width a row
// also simply has room — 190px for text against a tile's 80 — which is the
// measured half of the same point.
//
// The anatomy is deliberately the same as ControlGroupView's rows, at the same
// width, two pixels shorter. A group of actions and the Tools page are both
// lists of things to ask for, one inside the other, and there is no reason for
// them to be two shapes. They are not one component because they are driven from
// opposite ends — a group row renders an `IslandAction` and knows nothing about
// what it does, where this is written per action with its services bound in, the
// way a tile is. Extract on the second use that actually matches (RULES.md L1);
// this is not it.
//
// It owns no state. `running`, `status` and `hasMore` are bound to services by
// the caller and every gesture calls out.
Item {
    id: root

    property string icon: ""

    // The glyph the circle switches to while the action is running: a square,
    // which is what a stop button looks like everywhere else — and not a lit
    // copy of the icon that started it.
    property string activeIcon: ""

    property string label: ""

    // The one line under the name. What the action is set to, what it is doing,
    // or why it cannot be used. One line, always, and it elides.
    property string status: ""

    // Whether the thing this row starts is running right now. Fills the circle
    // in the danger accent and swaps the glyph, so "the machine is recording"
    // is legible from the page rather than from a tooltip.
    property bool running: false

    // The accent a running row wears. The danger colour for the recordings and
    // for dictation, which are the three things here that hold something open.
    property color runningColor: Config.dangerColor

    // Whether there is a level behind this row — the screenshot's modes and
    // timer, a recording's options. Draws the chevron and makes its column a
    // target.
    property bool hasMore: false

    // Whether that level is the one the panel currently has open. Turns the
    // chevron down and holds the row's hover tint, so a group that has taken
    // the whole surface still reads as belonging to this row when you come back
    // from it.
    property bool moreOpen: false

    // Whether the body and the chevron do *different* things. True for the
    // recordings and the screenshot — tap to act, tap the chevron for the
    // options — and false for a row whose only job is to go somewhere, where
    // either half takes you there.
    //
    // All it changes is the hairline: a split control has to show where the
    // split is, and a row with nothing to split has no line to draw. That is
    // the panel's third signal, after "no chevron, it just runs" and "chevron,
    // there is a level behind this".
    property bool split: true

    // Whether the row can be acted on. False for a tool that is not installed —
    // the row stays, because it is the one place that can *say* grim is missing,
    // and nothing it is given does anything.
    property bool interactive: true

    // ---- the row's signals ------------------------------------------------
    //
    // The same split ControlToggle has, for the same reason and with the same
    // names. `clicked` and `rightClicked` are the input *events*: the
    // MouseAreas below report them, and the keyboard ring makes them by calling
    // them on this root (`primaryAction` and `secondaryAction` in IslandModule,
    // which is what gives every row Shift+Enter for the chevron). `activated`
    // and `options` are the *actions*, and the caller handles those.
    //
    // They are separate so a row for a tool that is not installed swallows a
    // keyboard activation exactly as its hidden MouseArea already swallows a
    // pointer click — one place for the rule, so the two inputs cannot
    // disagree.
    signal clicked()
    signal activated()

    signal rightClicked()
    signal options()

    onClicked: {
        if (!root.interactive)
            return;

        IslandService.interact();
        root.activated();
    }

    onRightClicked: {
        if (!root.interactive || !root.hasMore)
            return;

        IslandService.interact();
        root.options();
    }

    implicitHeight: Config.controlToolRowHeight

    // The whole row is the keyboard target, not the circle inside it: this root
    // carries `clicked`, so IslandModule.collectKeyboardItems stops here and
    // skips the children — which is what makes the ring outline the row the
    // pointer would click, and what keeps the chevron's own MouseArea out of
    // the walk. Shift+Enter is how the keyboard reaches that.
    readonly property real keyboardRadius: root.height / 2

    readonly property string glyph:
        root.running && root.activeIcon !== "" ? root.activeIcon : root.icon

    // The row's own surface. A capsule, like a tile's, so the circle sitting in
    // it is concentric with the rounded end — see Config.controlToolRowInset,
    // which is derived from the two sizes for exactly that.
    //
    // Hover and press are brightness steps from the same ground, like every
    // other list in the island. Declared first so it draws behind the content.
    Rectangle {
        anchors.fill: parent

        radius: height / 2

        // A row whose level is open holds the hover step, so the group reads as
        // having come from here
        color: body.pressed ? Qt.alpha(Config.foregroundColor, 0.16)
             : body.containsMouse || more.containsMouse || root.moreOpen
                ? Qt.alpha(Config.foregroundColor, 0.12)
             : Qt.alpha(Config.foregroundColor, 0.07)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }

    Rectangle {
        id: circle

        anchors.left: parent.left
        anchors.leftMargin: Config.controlToolRowInset
        anchors.verticalCenter: parent.verticalCenter

        width: Config.controlToolIconSize
        height: Config.controlToolIconSize
        radius: width / 2

        color: root.running ? root.runningColor
            : Qt.alpha(Config.foregroundColor, 0.15)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }

        // Press feedback shrinks the circle, like every other button in the
        // island. Only the circle: shrinking the text with it would make the
        // whole row twitch.
        scale: body.pressed ? 0.88 : 1

        Behavior on scale {
            NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
        }

        Loader {
            anchors.centerIn: parent

            // An Icon with an empty name resolves `icons/.svg` and logs the
            // failed read whether or not it is visible, so it is loaded rather
            // than hidden. Same note as ControlSlider's icon.
            active: root.glyph !== ""

            sourceComponent: Component {
                Icon {
                    name: root.glyph
                    size: Config.controlToolGlyphSize
                    color: root.running ? Config.backgroundColor : Config.foregroundColor

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }
                }
            }
        }
    }

    Column {
        anchors.left: circle.right
        anchors.leftMargin: Config.controlToolRowGap
        anchors.right: root.hasMore ? chevronZone.left : parent.right
        // Kept off the capsule's rounded end — and off the chevron's divider —
        // so a long status elides before it reaches either rather than
        // appearing to run out of the row
        anchors.rightMargin: Config.controlToolRowInset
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

            // One line, always. A status that wrapped would change the row's
            // height and so the page's, which is a layout moving because a
            // mode name got longer.
            text: root.status
            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.55)
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // ---- the chevron, and its column --------------------------------------
    //
    // **The chevron is this panel's one sign that a control has a level behind
    // it**, and it means the same thing on a tile and on a row: there is more
    // here, and pointing at it goes there. What the *body* does is the control's
    // own thing — take the shot, start the recording, run the picker — or goes
    // there too, when it has nothing of its own (the assistant, the input
    // devices tile).
    //
    // A full-height column rather than a square around the glyph, which is the
    // one place this row and a tile differ: a row has the panel's whole width,
    // so 30px of trailing column still leaves 190 for the text, where on a tile
    // the same column would take 30 of about 80 and "Power saver" would not
    // survive it.
    //
    // Right-clicking anywhere on the row does the same thing, which is the
    // gesture this panel already uses for "the settings belonging to this
    // control" — a slider's device list opens that way too.
    Item {
        id: chevronZone

        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        visible: root.hasMore
        width: Config.controlToolChevronZone

        // The hairline, drawn only when the two halves do different things —
        // see `split`. Inset vertically so it reads as a divider inside the
        // capsule rather than a line drawn across it.
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            visible: root.split
            width: 1
            height: parent.height - Config.controlToolRowInset * 2
            color: Qt.alpha(Config.foregroundColor, 0.15)
        }

        // Pointing right while the level is closed and down while it is open,
        // which is a disclosure arrow's own vocabulary — and the same glyph a
        // menu row with a submenu wears, rotated the same way. The source svg
        // points left, so 180 is right and 270 is down.
        Icon {
            anchors.centerIn: parent

            name: "tray-chevron"
            size: Config.controlToolChevronSize
            rotation: root.moreOpen ? 270 : 180
            color: Config.foregroundColor
            opacity: root.moreOpen ? 0.9 : more.containsMouse ? 0.8 : 0.45

            Behavior on rotation {
                NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
            }

            Behavior on opacity {
                NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }
        }

        MouseArea {
            id: more

            anchors.fill: parent

            // Gated the same way the body is, and that is the point: one test
            // for "can this row be used", so the chevron cannot be live on a
            // row whose action is not. The group behind an uninstalled tool has
            // nothing worth reaching anyway — the row's own status line is
            // where the reason is.
            visible: root.interactive

            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            // Straight to the row's own signal, where the `hasMore` test and
            // `interact()` live, so the pointer and the keyboard run the same
            // path
            onClicked: root.rightClicked()
        }
    }

    // The body's target: everything the chevron's column is not. Declared after
    // the column so the column is the one above it where they would overlap —
    // which they do not, but the order is what guarantees that.
    MouseArea {
        id: body

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: root.hasMore ? chevronZone.left : parent.right

        // A row for a tool that is not installed takes no input. `visible`
        // rather than `enabled`, for the reason given in ControlSlider: a
        // disabled MouseArea is not reliably out of the input path (DI-008),
        // and the ring walks on `visible` anyway — though here the ring never
        // sees this one, because the root above it carries `clicked`.
        visible: root.interactive

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: mouse => {
            if (mouse && mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }
}
