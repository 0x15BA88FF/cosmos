import QtQuick

import "../../config"

// Circular button holding an icon: tinted circle bg, shrinks while
// pressed for feedback
Item {
    id: root

    property string icon: ""

    property int iconSize: 16

    // Tint of the button circle; overrides the default monochrome island
    // style, e.g. the red of a recording's stop button
    property color buttonColor: Qt.alpha(Config.foregroundColor, 0.15)

    // The glyph's own colour, for the one case the default cannot serve: a
    // button whose circle is *filled* with the foreground needs a dark glyph
    // on it, the same inversion ControlToggle's lit tiles use. Defaulted, so
    // every existing call site is unaffected.
    property color iconColor: Config.foregroundColor

    // Tint the circle takes while the cursor is over it.
    //
    // Opt-in, and deliberately so: hover tracking is only switched on once a
    // caller sets this. A `MouseArea` with `hoverEnabled` *consumes* hover
    // (it is single-winner, unlike a HoverHandler), and this component is
    // used right across the island — turning it on everywhere would change
    // who owns hover in forty places to style one button. Leave it unset and
    // the button behaves exactly as it always has.
    property color hoverColor: "transparent"
    readonly property bool tracksHover: root.hoverColor.a > 0
    readonly property bool hovered: root.tracksHover && area.containsMouse

    // Optional animated rotation for the icon, e.g. the tray chevron
    property real iconRotation: 0

    // Whether the button can be pressed. Opt-out, defaulting to true, so every
    // existing call site is unaffected. Same property, same meaning and same
    // mechanism as ToggleButton's: it gates `visible` on the MouseArea rather
    // than `enabled`, because a disabled MouseArea is not reliably out of the
    // input path (DI-008, agent guide §6 pitfall 1), and `visible` is also what
    // the keyboard ring walks.
    property bool interactive: true

    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal longClicked()

    // Opt-in long press: views that connect onLongClicked set this true so a
    // held left click fires the long action instead of a normal click
    property bool longClickEnabled: false

    implicitWidth: 24
    implicitHeight: 24

    // Press feedback shrinks the button instead of tinting the bg
    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.hovered ? root.hoverColor : root.buttonColor
        Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
    }

    Icon {
        name: root.icon
        size: root.iconSize
        anchors.centerIn: parent
        color: root.iconColor
        rotation: root.iconRotation
        Behavior on rotation { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        visible: root.interactive
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        hoverEnabled: root.tracksHover

        property bool longFired: false

        onPressed: longFired = false
        onCanceled: longFired = false

        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton && root.longClickEnabled) {
                longFired = true;
                root.longClicked();
            }
        }

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else if (mouse.button === Qt.MiddleButton)
                root.middleClicked();
            else if (!longFired)
                root.clicked();
            longFired = false;
        }
    }
}
