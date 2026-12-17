import QtQuick
import QtQuick.Layouts

import "../common"
import "../../config"
import "../../services"

// One app's notifications in the panel. A single notification renders as a
// plain card; a group with more members renders the newest card over a small
// stack and expands into a list.
//
// **The whole collapsed group is the control that opens it** — the card body,
// the peeking stack layers behind it, and the chevron. Individual
// notifications keep their own click, which invokes the sender's default
// action, so the two gestures never compete: inside an expanded group a click
// activates, outside one it expands. Collapsing again is the chevron or the
// expanded group's header row.
Item {
    id: root

    // Deliberately a plain property: marking this `required` stops the
    // Repeater's `modelData` context binding from resolving, so every group
    // delegate is built without a row.
    property var group: null

    property bool expanded: false

    signal toggleRequested()

    readonly property var info: root.group || ({})
    readonly property var notifications: root.info.notifications || []
    readonly property var latest: root.notifications.length > 0
        ? root.notifications[0] : null

    readonly property bool grouped: root.notifications.length > 1
    readonly property bool open: grouped && expanded
    readonly property int stackPeek: 6
    readonly property int stackLayers: grouped
        ? Math.min(root.notifications.length - 1, 2) : 0

    // ---- opening -------------------------------------------------------
    //
    // 1 expanded, 0 a collapsed stack. The group's height interpolates
    // between the two faces' own live heights off this progress rather than
    // animating `implicitHeight` directly, because either face can change
    // size *while* the group is moving: a card dismissed inside an expanded
    // group shrinks the list every frame, and a Behavior on the height itself
    // would restart from scratch on each of those frames and never reach its
    // own target (the same reason the island's conveyor keeps its animated
    // value apart from its target). One animation against live endpoints
    // settles exactly where it should no matter what the content does.
    property real openMorph: root.open ? 1 : 0

    Behavior on openMorph {
        NumberAnimation {
            duration: Config.animationDuration
            easing.type: Config.easingStandard
        }
    }

    readonly property real collapsedHeight:
        collapsedCard.height + root.stackLayers * root.stackPeek
    readonly property real expandedHeight: expandedColumn.implicitHeight

    implicitHeight: root.collapsedHeight
        + (root.expandedHeight - root.collapsedHeight) * root.openMorph

    // Mid-morph the face that is on its way out is taller than the group, so
    // the group has to clip. It also keeps a collapsed group's hidden
    // expanded list (see expandedColumn) from reaching out over the group
    // below it — clipping bounds hit testing as well as drawing.
    clip: true

    // Both faces are held at full opacity a little before the height has
    // finished, so the crossfade never parks two half-transparent cards on
    // top of each other at the midpoint.
    readonly property real crossfadeGain: 1.4
    readonly property real openFade:
        Math.min(1, root.openMorph * root.crossfadeGain)
    readonly property real collapsedFade:
        Math.min(1, (1 - root.openMorph) * root.crossfadeGain)

    // Catches clicks on the parts of a collapsed stack that are not the card
    // itself: the two layers peeking out behind and below it. Declared first
    // so it sits under the card, whose own body MouseArea claims clicks on the
    // card (and expands, via bodyExpands) while its buttons claim theirs.
    //
    // `visible`, not `enabled`: a disabled ancestor does not reliably remove a
    // subtree from the input path in this codebase (DI-008), and an expanded
    // group must not catch the gaps between its cards.
    MouseArea {
        anchors.fill: parent
        visible: root.grouped && !root.open
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggleRequested()

        // Pointer-only, like the media card's seek track: it covers the whole
        // group, and the card it sits under already expands it (bodyExpands),
        // so leaving it in the ring would be one stop that does nothing new
        // over a target the size of everything beneath it.
        property bool keyboardSkip: true
    }

    Column {
        id: expandedColumn

        width: parent.width
        opacity: root.openFade
        // Stays visible (just transparent) rather than being switched off
        // below a threshold: toggling `visible` tears down and rebuilds this
        // column's whole scene graph — every card's text layout, icons and
        // image — and lands that hitch right at the start of the expand
        // animation, which is the one moment it would be seen. NotificationView
        // keeps the panel itself visible for the same reason.
        visible: true
        // An item at opacity 0 still takes input, so the face on its way out
        // must not sit over the one coming in. Whichever face the group is
        // heading *to* owns the clicks for the whole morph: expanding, that is
        // this list (a click activates a notification); collapsing, it is the
        // card below (a click opens the group again). The collapsed card is
        // declared last, so leaving this at -1 puts it under both that card
        // and the whole-stack MouseArea above.
        z: root.open ? 1 : -1
        spacing: Config.notificationCardSpacing

        // The ring leaves and enters on *state*, never on the cross-fade: both
        // faces stay `visible` throughout it (see above), and the walk reads
        // `visible`, so without this a collapsed group put its whole hidden
        // list in the ring and the selection could land on a card nobody can
        // see. The face the group is heading to is the face the keyboard gets,
        // which is the same rule the clicks already follow.
        property bool keyboardSkip: !root.open

        Item {
            width: parent.width
            height: headerRow.implicitHeight

            // Clicking the header collapses the group again, mirroring the
            // click that opened it
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleRequested()

                // Pointer-only: this is the whole header row, and the chevron
                // at the end of it is the keyboard's way to collapse the group
                property bool keyboardSkip: true
            }

            RowLayout {
                id: headerRow

                anchors.fill: parent
                spacing: 10

                AppTile {
                    notification: root.latest
                    size: 20
                }

                Text {
                    Layout.fillWidth: true
                    text: root.info.appName || ""
                    color: Qt.alpha(Config.foregroundColor, 0.62)
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Text {
                    text: root.notifications.length === 1
                        ? "1 notification"
                        : root.notifications.length + " notifications"
                    color: Qt.alpha(Config.foregroundColor, 0.38)
                    font.pixelSize: 10
                }

                IconButton {
                    implicitWidth: 22
                    implicitHeight: 22
                    icon: "tray-chevron"
                    iconSize: 12
                    // Turns with the collapsed card's chevron (IconButton
                    // animates its own rotation), so through the crossfade
                    // the two read as one chevron swinging round rather than
                    // one hint being swapped for another
                    iconRotation: root.open ? 90 : -90
                    buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                    onClicked: root.toggleRequested()
                }
            }
        }

        Repeater {
            model: root.notifications

            delegate: NotificationCard {
                width: root.width
                notification: modelData
            }
        }
    }

    // The two layers peeking out behind the collapsed card. They fade with
    // the card they belong to, so opening the group dissolves the whole
    // collapsed face at once instead of leaving its stack behind for a frame.
    Rectangle {
        visible: root.stackLayers >= 2
        opacity: root.collapsedFade
        x: root.stackPeek * 2
        y: root.stackPeek * 2
        width: root.width - root.stackPeek * 4
        height: collapsedCard.height
        radius: Config.notificationCardRadius
        color: Qt.tint(Config.backgroundColor,
                       Qt.alpha(Config.foregroundColor, 0.035))
        border.width: 1
        border.color: Qt.alpha(Config.foregroundColor, 0.06)
        z: -2
    }

    Rectangle {
        visible: root.stackLayers >= 1
        opacity: root.collapsedFade
        x: root.stackPeek
        y: root.stackPeek
        width: root.width - root.stackPeek * 2
        height: collapsedCard.height
        radius: Config.notificationCardRadius
        color: Qt.tint(Config.backgroundColor,
                       Qt.alpha(Config.foregroundColor, 0.045))
        border.width: 1
        border.color: Qt.alpha(Config.foregroundColor, 0.07)
        z: -1
    }

    // Crossfades with the expanded list instead of being switched off, for
    // the reasons in expandedColumn above.
    //
    // Wrapped so the group's crossfade applies *over* the card's own opacity
    // — the dim it takes while being swiped, the fade of its exit — instead
    // of replacing the binding that drives them. Nested opacities multiply,
    // and the card keeps its own.
    Item {
        width: root.width
        height: collapsedCard.height
        opacity: root.collapsedFade

        // The other half of expandedColumn's gate: an open group's collapsed
        // card is still in the scene and still `visible`, and the ring must
        // not walk onto the stacked card standing behind the list
        property bool keyboardSkip: root.open

        NotificationCard {
            id: collapsedCard

            width: root.width
            notification: root.latest
            groupCount: root.notifications.length
            bodyExpands: root.grouped
            chevronRotation: root.open ? 90 : -90

            onExpandRequested: root.toggleRequested()
        }
    }
}
