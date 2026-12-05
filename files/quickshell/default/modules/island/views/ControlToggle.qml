import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One tile in the control centre's toggle grid: a round icon button, then the
// control's name with a one-line status under it.
//
// There is no card behind it. The tile sits directly on the panel, and the
// whole row is the click target rather than just the circle — a name and a
// status line that read as part of the control but cannot be clicked are a
// smaller target than the control looks like.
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

    signal clicked()

    implicitHeight: Config.controlTileHeight

    // The whole tile is the keyboard target, not the circle inside it: this
    // root carries `clicked`, so IslandModule.collectKeyboardItems stops here
    // and skips the children — which is what makes the ring outline the row
    // the pointer would click rather than just its icon.
    //
    // And it declares the corner the row actually wears. Without this the ring
    // guesses half the shorter side, which is right for a round button and
    // wrong for a wide row: a 40px-tall tile would come back wearing a
    // 20px capsule around a 10px corner (see IslandModule.selectionRing).
    readonly property real keyboardRadius: Config.controlMenuRowRadius

    readonly property string glyph:
        !root.active && root.offIcon !== "" ? root.offIcon : root.icon

    // The circle. Solid accent while active, a dim tint while off — the same
    // treatment ToggleButton gives the island's other toggles, at the larger
    // size this grid uses.
    Rectangle {
        id: circle

        anchors.left: parent.left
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
    // the text. Hover is a brightness step on the row, like the launcher's and
    // the menu's rows: the grid stays monochrome and the tint says which tile
    // the click will land on.
    MouseArea {
        id: area

        anchors.fill: parent

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        // Takes no argument: the keyboard ring activates a MouseArea target by
        // calling clicked(null), and the tile does the same thing whichever
        // input reached it
        onClicked: {
            IslandService.interact();
            root.clicked();
        }
    }

    // The hover tint, behind everything. Declared after the MouseArea so it
    // can read it, and given a negative z so it still draws underneath the
    // content — a rounded rectangle over the text would hide it.
    //
    // A tint is not a container: it appears under the cursor and says which
    // tile a click will land on, which is the same brightness step the
    // launcher's and the menu's rows use. The tile still has nothing behind it
    // at rest, which is the point.
    Rectangle {
        anchors.fill: parent

        z: -1
        radius: Config.controlMenuRowRadius
        color: area.containsMouse
            ? Qt.alpha(Config.foregroundColor, 0.07) : "transparent"

        Behavior on color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }
}
