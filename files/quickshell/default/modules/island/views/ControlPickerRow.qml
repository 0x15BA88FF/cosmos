import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One row of a picker: a network in range, a Bluetooth device.
//
// **It is a group row's anatomy with a live status line and one destructive
// second gesture**, which is why it is its own component rather than either of
// the two it resembles. A `ControlGroupView` row draws a *catalogue node* — it
// reads `kind`, `ready`, `valueText` and holds the confirm timers — and these
// rows have no node behind them: a `WifiNetwork` is not an action, it is a
// thing you can be on. A `ControlDeviceList` row is closer (it is a list of
// hardware) but it is a one-line pick with a tick, and a network needs two
// lines: the name, and whether we are on it, saved it, or merely can see it.
//
// So: the group row's metrics and the device list's windowed scroll, with a
// trailing control. Both pickers draw this, which is the second use — the point
// at which a shape gets extracted and not before (RULES.md L1).
//
// It owns nothing. The caller binds every line and handles both gestures; what
// is in range is NetworkService's and BluetoothService's.
Item {
    id: root

    property string glyph: ""
    property string label: ""
    property string status: ""

    // The glyph's own tint while the row is *not* the one that is on — a
    // Wi-Fi row's signal strength, say. Separate from `accentColor`, which
    // only ever applies to the active row's filled circle: a row can want to
    // say something about itself through colour while it is still merely one
    // of the choices, which is a question accentColor was never asked before
    // (every other caller is monochrome here, so the default reproduces
    // exactly what every row drew before this existed).
    property color glyphColor: Config.foregroundColor

    // Whether this row is the one that is *on* — the network we are joined to,
    // the headset that is connected. Fills the glyph's circle, the same white
    // disc with a dark glyph every other active control in this panel wears.
    property bool active: false

    property color accentColor: Config.foregroundColor

    // Whether something is in flight: a join being negotiated, a pairing being
    // agreed. The circle breathes while it is, which is the only honest thing a
    // row can say about a radio handshake — there is no progress to report, only
    // that it has not finished.
    //
    // The animation runs *only* while this is true, so an idle picker does no
    // per-frame work (which is the clock panel's rule and the island's).
    property bool busy: false

    // Whether the row can be acted on at all. False for a network this shell
    // cannot join — an enterprise one it has never seen — which stays in the
    // list, dimmed, because "there is a network here and you cannot have it
    // from this panel" is worth being able to read.
    property bool interactive: true

    // ---- the second gesture -------------------------------------------------
    //
    // Forget this network, forget this device. It is on a right click (and
    // Shift+Enter) *and* on the trailing button, which is the same pair the
    // tiles have: the gesture is this panel's one way of saying "the thing
    // behind this control", and the button is what makes it discoverable.
    //
    // Keyboard reachability is why the gesture exists at all rather than the
    // button alone. The ring stops at whichever item carries `clicked` and does
    // not walk its children (IslandModule.collectKeyboardItems), so a button
    // nested in a row the ring has already claimed can never be selected — the
    // row's own `rightClicked` is the keyboard's only route to it.
    property bool hasAction: false
    property string actionIcon: "trash-2"

    signal clicked()
    signal activated()

    signal rightClicked()
    signal action()

    onClicked: {
        if (!root.interactive)
            return;

        IslandService.interact();
        root.activated();
    }

    onRightClicked: {
        if (!root.hasAction)
            return;

        IslandService.interact();
        root.action();
    }

    implicitWidth: Config.controlWidth
    implicitHeight: Config.controlGroupRowHeight

    // The corner the bed actually wears, so the keyboard ring traces the row
    // rather than guessing a capsule from its proportions (see
    // IslandModule.selectionRing)
    readonly property real keyboardRadius: Config.controlGroupRowRadius

    opacity: root.interactive ? 1 : 0.45

    Behavior on opacity {
        NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    // The bed, with the hover and press steps every list in the island uses
    Rectangle {
        anchors.fill: parent

        z: -1
        radius: Config.controlGroupRowRadius

        color: area.pressed
            ? Qt.alpha(Config.foregroundColor, 0.16)
            : area.containsMouse
                ? Qt.alpha(Config.foregroundColor, 0.09)
                : Qt.alpha(Config.foregroundColor, 0.04)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }

    Rectangle {
        id: circle

        anchors.left: parent.left
        anchors.leftMargin: Config.controlGroupRowInset
        anchors.verticalCenter: parent.verticalCenter

        width: Config.controlGroupIconSize
        height: Config.controlGroupIconSize
        radius: width / 2

        color: root.active
            ? root.accentColor : Qt.alpha(Config.foregroundColor, 0.12)

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }

        // Breathing while a handshake is in flight. Stopped — and reset to
        // opaque — the moment it is not, so nothing animates in an idle panel.
        SequentialAnimation on opacity {
            running: root.busy
            loops: Animation.Infinite
            alwaysRunToEnd: false

            NumberAnimation { to: 0.35; duration: 520; easing.type: Config.easingStandard }
            NumberAnimation { to: 1; duration: 520; easing.type: Config.easingStandard }

            onRunningChanged: if (!this.running) circle.opacity = 1
        }

        Loader {
            anchors.centerIn: parent

            // See the Icon note in ControlSlider: an Icon with an empty name
            // resolves `icons/.svg` and logs a failure whether or not it is
            // visible, so it is loaded rather than hidden.
            active: root.glyph !== ""

            sourceComponent: Component {
                Icon {
                    name: root.glyph
                    size: Config.controlGroupGlyphSize
                    color: root.active ? Config.backgroundColor : root.glyphColor

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }
                }
            }
        }
    }

    Column {
        anchors.left: circle.right
        anchors.leftMargin: Config.controlGroupRowGap
        anchors.right: trailing.left
        anchors.rightMargin: Config.controlGroupRowGap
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
            // height and so the surface's, which is a layout moving because an
            // SSID got longer.
            text: root.status
            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.55)
            elide: Text.ElideRight
            maximumLineCount: 1
            visible: root.status !== ""
        }
    }

    // The trailing column. It keeps its width whether or not it holds anything,
    // so the name column is the same width on every row and the text does not
    // shift as a network is saved or forgotten.
    Item {
        id: trailing

        anchors.right: parent.right
        anchors.rightMargin: Config.controlGroupRowInset
        anchors.verticalCenter: parent.verticalCenter

        width: Config.controlPickerActionSize
        height: Config.controlPickerActionSize

        // A bare glyph, not a disc. The same shape a group row's trailing
        // column wears — the tick, the chevron, the value on the capture rows —
        // so a row in a picker and a row behind a tile's chevron read as the
        // same kind of thing. It used to be a filled circle, which made the one
        // control on the right of a Wi-Fi row louder than the network it
        // belonged to.
        //
        // The destructive warning moved into the glyph's own colour, which is
        // where this panel says it everywhere else (see the group row's
        // hold-to-confirm, which tints its glyph rather than its bed).
        Icon {
            anchors.centerIn: parent

            visible: root.hasAction

            name: root.actionIcon
            size: Config.controlPickerActionGlyph
            color: actionArea.containsMouse
                ? Config.dangerColor : Config.foregroundColor
            opacity: actionArea.containsMouse ? 1 : 0.5

            Behavior on color {
                ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }

            Behavior on opacity {
                NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
            }
        }
    }

    // The row's own target, under the trailing button's. Hidden rather than
    // disabled when the row cannot be acted on, so it is out of the input path
    // *and* out of the keyboard ring — which walks on `visible` alone, and for
    // which `enabled: false` would not be enough anyway (DI-008).
    MouseArea {
        id: area

        anchors.fill: parent

        visible: root.interactive || root.hasAction
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // Straight to the root's signals, where the interactive test and
        // `interact()` live — so a pointer click and the ring's activation run
        // one path. The ring calls `clicked()` with no argument, which is why
        // the button is read off the event rather than from a second handler.
        onClicked: mouse => {
            if (mouse && mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }

    // The trailing button's own target, declared after the row's so it wins
    // where they overlap. Straight to `rightClicked` rather than to `action`,
    // so the button, the right click and Shift+Enter are one path.
    MouseArea {
        id: actionArea

        anchors.fill: trailing

        visible: root.hasAction
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: root.rightClicked()
    }
}
