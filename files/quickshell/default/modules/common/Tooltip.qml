import QtQuick

import "../../config"

// Hover tooltip: declared inside any item, fills it, and after hovering it
// for the show delay fades in a small dark bubble carrying `text`
//
// The bubble re-parents itself to the window when shown so it can escape
// clipping containers, e.g. the island's pill
Item {
    id: root

    // Text carried by the bubble
    property string text: ""

    // Hover time before the bubble appears
    property int showDelay: 500

    // Gap between the item and the bubble, also kept from the window edges
    // when clamping the bubble on screen
    property int margin: 6

    anchors.fill: parent

    readonly property var window: Window.window

    HoverHandler {
        id: hoverHandler

        onHoveredChanged: {
            if (hovered)
                showTimer.restart();
            else
                root.hide();
        }
    }

    Timer {
        id: showTimer

        interval: root.showDelay
        // Extra guard: never show if hover was already lost
        onTriggered: if (hoverHandler.hovered)
            bubble.show()
    }

    // The bubble re-parents itself to the window when shown, so without
    // this it would outlive this item and stay on screen forever if the
    // item is destroyed mid-hover (e.g. the island hides or switches views)
    Component.onDestruction: bubble.destroy()

    function hide(): void {
        // Stop the pending show, or it would pop the bubble up after the
        // cursor already left, with nothing left to hide it again
        showTimer.stop();
        bubble.hide();
    }

    Rectangle {
        id: bubble

        property bool shown: false

        width: bubbleText.implicitWidth + 20
        height: bubbleText.implicitHeight + 12
        radius: 8
        color: Config.backgroundColor
        border.width: 1
        border.color: Qt.alpha(Config.foregroundColor, 0.2)

        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        // Never intercept input meant for what's under it
        enabled: false

        Text {
            id: bubbleText

            anchors.centerIn: parent
            text: root.text
            color: Config.foregroundColor
            font.pixelSize: 12
        }

        function show(): void {
            if (!root.window)
                return;

            // Position the bubble just below the item, flipping above when
            // that would push it out of the window; clamped horizontally so
            // narrow items near an edge stay on screen
            const scene = root.mapToItem(null, 0, 0);

            bubble.parent = root.window.contentItem;
            bubble.x = Math.max(root.margin, Math.min(
                scene.x + (root.width - bubble.width) / 2,
                root.window.width - bubble.width - root.margin));
            bubble.y = scene.y + root.height + root.margin + bubble.height <= root.window.height
                ? scene.y + root.height + root.margin
                : scene.y - root.margin - bubble.height;

            bubble.shown = true;
        }

        function hide(): void {
            bubble.shown = false;
        }
    }
}
