import Quickshell.Services.Notifications
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

import "../common"
import "../../config"
import "../../services"

// One notification card. Used directly as a toast and inside the panel's
// groups. Dragging horizontally past a quarter of the card width dismisses
// it; a quiet click focuses the sender's window or launches its entry.
Rectangle {
    id: root

    // Deliberately a plain property: marking this `required` stops the
    // Repeater's `modelData` context binding from resolving, so cards render
    // with no notification details.
    property var notification: null

    property bool toast: false

    // How many notifications this card's group holds, this one included. The
    // badge and the chevron appear once it is more than one.
    //
    // This counts the whole group rather than the members hidden behind it
    // ("+2"), because the badge is a circle now: a bare total reads correctly
    // in one, where a "+N" has to explain itself.
    property int groupCount: 1
    readonly property bool stacked: root.groupCount > 1

    // A click on the card body expands its group instead of activating the
    // notification. Set on the collapsed card of a stacked group, where the
    // whole stack is the affordance for opening it and the chevron is a hint,
    // not the only target.
    property bool bodyExpands: false

    // Which way the stack chevron points. The group that owns this card turns
    // it as it opens, so the hint rotates into the expanded header's chevron
    // instead of the two swapping places.
    property real chevronRotation: -90

    signal expandRequested()

    readonly property var info: root.notification || ({})
    readonly property bool critical:
        root.info.urgency === NotificationUrgency.Critical

    // The actions that get their own button. The primary action is
    // deliberately not among them: clicking the card body performs it
    // already (NotificationService.activate), and a button for it would be a
    // second control for one action — labelled, if the sender bothered, with
    // whatever it chose for a key it expected nobody to render.
    readonly property var extraActions: (root.info.actions || []).filter(
        a => a && String(a.identifier).toLowerCase() !== "default")
    readonly property bool hovered: hoverHandler.hovered
    readonly property int padding: Config.notificationPadding
    readonly property int iconSize: toast ? 26 : 30
    readonly property int previewHeight: toast ? 84 : 120

    property real dragX: 0
    property double nowMs: Date.now()

    // ---- exit ----------------------------------------------------------
    //
    // The card plays its own removal and the tracked set is only changed once
    // that is over. The indirection is what makes the animation possible at
    // all: the panel and the toast stack are Repeaters over plain JS arrays,
    // so the frame either list changes every delegate is destroyed and
    // rebuilt (which is also why the panel keeps the expanded group keys
    // rather than the delegates) — there is no remove transition to hang an
    // exit on, and a dismissed card would simply blink out. AlertCard closes
    // itself the same way.
    //
    // Whether this card is leaving is the service's to remember, not the
    // delegate's (NotificationService.closingIds): a card rebuilt mid-exit
    // because its neighbour left first must stay gone instead of popping back
    // to full size with a fresh lifespan.
    readonly property bool closing: NotificationService.isClosing(root.notification)

    // How much of its height the card is still taking: 1 full, 0 gone. The
    // second phase of the exit, and the only part that is the delegate's own
    // — `closing` fades the card out and carries it the rest of the way off,
    // and this then gives its height back so the cards below rise into the
    // gap, so a swipe does not melt while it is still sliding.
    //
    // A factor driven by an explicit animation rather than a Behavior on
    // `height`, because the height has to be free to follow its content: a
    // freshly built delegate measures its text before it has been given its
    // final width, and *every* change to the tracked set rebuilds every
    // delegate, so animating that too made the whole list visibly breathe
    // back into place after each dismissal (measured: ~74px of overshoot
    // across an eight-card panel, easing out over a quarter-second). Gating
    // such a Behavior on `closing` does not work either — whether the gate or
    // the height sees the change first is binding-order luck, and measured it
    // lost, snapping the collapse the animation was there for.
    property real collapse: 1

    NumberAnimation {
        id: collapseOut

        target: root
        property: "collapse"
        to: 0
        duration: Config.animationDuration
        easing.type: Config.easingStandard
    }

    // A card rebuilt while it was already leaving resumes as absent, rather
    // than taking its height back for the rest of the exit
    Component.onCompleted: if (root.closing) root.collapse = 0;

    // The collapse hangs off the *fact* that the card is leaving, not off the
    // gesture that started it, so a close begun anywhere — including straight
    // through the service — still animates. A swipe is the one case that
    // holds it back, by the length of the slide.
    onClosingChanged: {
        if (!root.closing) {
            // A close called off: take the room back rather than sit there
            // invisible. Nothing does this today — finishClosing() only ever
            // clears a card's entry once the notification itself is gone —
            // but a card that can be left occupying no space and showing
            // nothing is not a state worth leaving reachable.
            collapseOut.stop();
            slideOut.stop();
            root.collapse = 1;
            root.dragX = 0;
            return;
        }

        if (!slideOut.running)
            collapseOut.restart();
    }

    // `direction` is 0 to close in place (the × button, an expiry) or ±1 to
    // carry the card out that way first (a completed swipe).
    function close(direction, expiry) {
        if (root.closing)
            return;

        if (direction !== 0) {
            root.dragX = direction * (root.width + 60);
            // Started before the service is told, so the handler above sees
            // it running and leaves the collapse to it
            slideOut.restart();
        }

        NotificationService.beginClosing(root.notification, expiry);
    }

    Timer {
        id: slideOut

        interval: Config.durationQuick
        repeat: false
        onTriggered: collapseOut.restart()
    }

    // Hands the removal to the service once the exit has played out. One
    // interval for both paths — long enough for the slide *and* the collapse
    // — because by then the card is invisible either way and what it is
    // waiting on is only the model catching up.
    Timer {
        id: handOff

        running: root.closing
        interval: Config.durationQuick + Config.animationDuration + 20
        repeat: false

        onTriggered: NotificationService.finishClosing()
    }

    implicitHeight: content.implicitHeight + root.padding * 2
    // Taken apart from implicitHeight, which stays the card's full content
    // height throughout: the stacks measure their *target* size from that
    // one (see NotificationToast.targetContentHeight) while this is what the
    // layout actually lays out.
    height: root.implicitHeight * root.collapse
    clip: root.collapse < 1

    radius: Config.notificationCardRadius
    color: root.critical
        ? Qt.tint(Config.backgroundColor, Qt.alpha(Config.dangerColor, 0.16))
        : Qt.tint(Config.backgroundColor, Qt.alpha(Config.foregroundColor, 0.055))
    border.width: 1
    border.color: root.critical
        ? Qt.alpha(Config.dangerColor, 0.65)
        : Qt.alpha(Config.foregroundColor, 0.09)

    transform: Translate { x: root.dragX }

    // A card being dragged dims as it goes, as a hint that letting go here
    // gets rid of it; a closing one goes all the way out.
    readonly property real dragFade:
        1 - Math.min(Math.abs(root.dragX) / Math.max(1, root.width), 0.7)

    opacity: root.closing ? 0 : root.dragFade

    // A card on its way out leaves the keyboard ring with its whole subtree,
    // for the reason its body MouseArea is disabled below: it is still on
    // screen for the length of its exit, and activating or dismissing
    // something already gone is not a gesture anyone meant to make. Declared
    // here rather than on each target because the skip covers the subtree.
    property bool keyboardSkip: root.closing

    Behavior on dragX {
        enabled: !body.dragged
        NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    // Disabled mid-drag for the same reason dragX's is: while the finger is
    // down the card tracks it raw, with no animation lagging behind it.
    Behavior on opacity {
        enabled: !body.dragged
        NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    // Body click and horizontal swipe-to-dismiss. Declared before the
    // content so buttons in the header and action row (added later, above
    // it) still receive their own clicks.
    MouseArea {
        id: body

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        // A card on its way out is no longer a target: it is still on screen
        // for the length of its exit, and grabbing or activating something
        // already gone is not a gesture anyone meant to make
        enabled: !root.closing
        // The whole body does something on click — the notification's primary
        // action, or expanding the group it stands for — so it says so. This
        // area is above the group's own catch-all, which already points, so
        // without this the one part of a collapsed stack that reads as not
        // clickable was the card itself.
        cursorShape: Qt.PointingHandCursor

        // The ring traces the card's own corner. Without this the radius is
        // guessed as half the shorter side, which for a card is tens of pixels
        // — a capsule drawn around a 12px corner.
        property real keyboardRadius: Config.notificationCardRadius

        property bool dragged: false
        property bool suppressClick: false
        property real pressSceneX: 0

        onPressed: mouse => {
            dragged = false;
            suppressClick = false;
            pressSceneX = mapToItem(null, mouse.x, mouse.y).x;
        }

        onPositionChanged: mouse => {
            if (!pressed)
                return;

            const dx = mapToItem(null, mouse.x, mouse.y).x - pressSceneX;
            if (!dragged && Math.abs(dx) > 6)
                dragged = true;
            if (dragged)
                root.dragX = dx;
        }

        onReleased: {
            if (!dragged)
                return;

            const dismiss = Math.abs(root.dragX) > root.width * 0.28;
            dragged = false;
            suppressClick = true;

            if (dismiss)
                root.close(root.dragX > 0 ? 1 : -1, false);
            else
                root.dragX = 0;
        }

        onClicked: {
            if (suppressClick)
                return;

            if (root.bodyExpands)
                root.expandRequested();
            else
                NotificationService.activate(root.notification);
        }
    }

    HoverHandler {
        id: hoverHandler
    }

    // Auto-dismiss. Critical cards stay until acted on; hovering pauses the
    // countdown, and the panel suppresses it by removing the toast entirely.
    Timer {
        id: toastTimer

        interval: NotificationService.toastTimeout(root.notification)
        running: root.toast && root.notification !== null
            && !root.critical && !root.hovered && !root.closing
        repeat: false

        // Expires through the card's own exit, so a toast that runs out
        // leaves the same way one you dismiss does
        onTriggered: root.close(0, true)
    }

    // Keeps "now" / "2m" labels fresh without binding a timer per second
    Timer {
        interval: 30000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.nowMs = Date.now()
    }

    Column {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        anchors.topMargin: root.padding
        // Gap between the card's bands: the header row, the summary, the body,
        // the preview and the action row. The panel gets more room than a
        // toast, which stays deliberately compact.
        spacing: root.toast ? 7 : 10

        RowLayout {
            width: parent.width
            spacing: 10

            AppTile {
                Layout.alignment: Qt.AlignTop
                notification: root.notification
                size: root.iconSize
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: (root.info.appName || "") !== ""
                        ? root.info.appName
                        : (root.info.desktopEntry || "")
                    color: Qt.alpha(Config.foregroundColor, 0.62)
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Text {
                    text: NotificationService.relativeTime(
                        root.info.id, root.nowMs)
                    color: Qt.alpha(Config.foregroundColor, 0.38)
                    font.pixelSize: 10
                }
            }

            CountBadge {
                Layout.alignment: Qt.AlignVCenter
                visible: root.stacked
                count: root.groupCount
                badgeColor: Qt.alpha(Config.foregroundColor, 0.1)
                textColor: Qt.alpha(Config.foregroundColor, 0.75)
            }

            // The chevron stays as the explicit hint that this stack opens,
            // even though the whole card now does it (bodyExpands).
            IconButton {
                Layout.alignment: Qt.AlignVCenter
                visible: root.stacked
                implicitWidth: 22
                implicitHeight: 22
                icon: "tray-chevron"
                iconSize: 12
                iconRotation: root.chevronRotation
                buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                onClicked: root.expandRequested()
            }

            IconButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 22
                implicitHeight: 22
                icon: "x"
                iconSize: 11
                buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                onClicked: root.close(0, false)
            }
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.info.summary || ""
            color: Config.foregroundColor
            font.pixelSize: 13
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.info.body || ""
            color: Qt.alpha(Config.foregroundColor, 0.66)
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: root.toast ? 2 : 8
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        // A `Rectangle { radius; clip: true }` does not round what is inside
        // it — Qt's clip is a rectangle, so the frame had soft corners and the
        // image squared them straight off again. ClippingRectangle clips to
        // the radius for real (the media card's artwork disc uses it for the
        // same reason). It costs a render pass, which is why it is here and
        // not on every rounded thing in the shell.
        ClippingRectangle {
            id: imageFrame

            width: parent.width
            height: root.previewHeight
            radius: Config.notificationImageRadius
            // Toasts stay compact; the panel shows the attached preview
            visible: !root.toast && root.notification !== null
                && preview.status === Image.Ready
            color: Qt.alpha(Config.foregroundColor, 0.04)

            Image {
                id: preview

                anchors.fill: parent
                source: root.info.image || ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
            }
        }

        Flow {
            width: parent.width
            spacing: 6
            visible: actionRepeater.count > 0

            Repeater {
                id: actionRepeater

                model: root.extraActions

                delegate: Rectangle {
                    id: action

                    required property var modelData

                    width: actionLabel.implicitWidth + 20
                    height: 24
                    radius: height / 2
                    color: actionArea.containsMouse
                        ? Qt.alpha(Config.foregroundColor, 0.18)
                        : Qt.alpha(Config.foregroundColor, 0.1)

                    Behavior on color {
                        ColorAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
                    }

                    Text {
                        id: actionLabel

                        anchors.centerIn: parent
                        text: action.modelData.text
                        color: Config.foregroundColor
                        font.pixelSize: 11
                    }

                    MouseArea {
                        id: actionArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // invoke() already dismisses non-resident notifications
                        onClicked: action.modelData.invoke()
                    }
                }
            }
        }
    }
}
