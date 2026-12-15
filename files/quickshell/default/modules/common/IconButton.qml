import QtQuick

import "../../config"

// Circular button holding an icon: tinted circle bg, shrinks while
// pressed for feedback
Item {
    id: root

    property string icon: ""

    // An optional word beside the glyph, which turns the circle into a
    // capsule. Empty by default, so every existing call site is a circle
    // exactly as it was — this component is used right across the island and
    // the label is wanted in a handful of places, not everywhere.
    //
    // Why a property here rather than a Text next to each button that needs
    // one: the capsule has to size itself from the word, and a caller laying
    // out its own label would have to re-derive the glyph inset, the gap and
    // the trailing pad to keep the two ends looking even. Those three numbers
    // live here and in ControlTabs, which is the same capsule at a different
    // call site, and nowhere else.
    property string label: ""

    property int labelSize: 10

    // The gap between glyph and word, and the padding after the word. The
    // trailing pad matches the leading inset a centred glyph already has, so
    // the word sits the same distance from the capsule's end as the glyph does
    // from its start — the rule ControlTabs states at length.
    property int labelGap: 4
    readonly property int labelPad: (root.implicitHeight - root.iconSize) / 2

    readonly property bool hasLabel: root.label !== ""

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

    // A circle without a label, a capsule with one. Callers that set an
    // explicit `width` keep it — the label only decides the *implicit* size,
    // which is what an unsized caller lays out against.
    implicitWidth: root.hasLabel
        ? root.implicitHeight + root.labelGap + caption.implicitWidth + root.labelPad
        : 24
    implicitHeight: 24

    // Press feedback shrinks the button instead of tinting the bg
    scale: area.pressed ? 0.85 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    Rectangle {
        anchors.fill: parent
        // `height / 2` rather than `width / 2`: identical for the circle every
        // existing caller draws, and the difference between a capsule and a
        // lozenge once a label makes the button wider than it is tall.
        radius: height / 2
        color: root.hovered ? root.hoverColor : root.buttonColor
        Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
    }

    Icon {
        id: glyph

        name: root.icon
        size: root.iconSize
        // Centred in the whole button when it is a circle; pinned to the
        // leading end, centred in a square of the button's height, once a word
        // follows it — which is what keeps the glyph in the same place whether
        // or not it has one.
        anchors.horizontalCenter: root.hasLabel ? undefined : parent.horizontalCenter
        anchors.left: root.hasLabel ? parent.left : undefined
        anchors.leftMargin: root.hasLabel ? (root.height - root.iconSize) / 2 : 0
        anchors.verticalCenter: parent.verticalCenter
        color: root.iconColor
        rotation: root.iconRotation
        Behavior on rotation { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
    }

    // The word, when there is one. Always instantiated — an empty Text costs
    // nothing and measures zero, and `implicitWidth` above reads it, so a
    // Loader here would hand the layout a width of zero on the way in.
    //
    // It takes `iconColor` rather than the foreground outright: a button whose
    // circle is filled needs a dark glyph, and a word beside that glyph that
    // did not invite itself to the same inversion would be the one part of the
    // button still painted for the old background.
    Text {
        id: caption

        visible: root.hasLabel
        anchors.left: glyph.right
        anchors.leftMargin: root.labelGap
        anchors.verticalCenter: parent.verticalCenter

        text: root.label
        font.pixelSize: root.labelSize
        font.bold: true
        color: root.iconColor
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
