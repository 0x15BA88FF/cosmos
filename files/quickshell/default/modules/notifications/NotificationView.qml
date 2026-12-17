import QtQuick

import "../../config"
import "../../services"

// The notification centre: the surface the island pill morphs into. The pill
// takes this surface's size and rounded outline, with the cycled view fading
// out behind it.
//
// `targetHeight` is the size the pill should take; `reservedHeight` holds that
// size through the close morph so the layer surface only shrinks after the
// pill has finished animating back.
//
// Only the centre lives here. Arriving toasts are not an island surface at all
// — they float below the island as their own stack (see NotificationToast),
// so a notification never takes the island away from what it was showing
// (DI-041).
Item {
    id: root

    readonly property bool active: NotificationService.panelOpen

    // The surface the island's keyboard ring walks, and the one that answers
    // its scrolling hooks: the panel itself, not this wrapper. This item is
    // only the size bookkeeping above. See IslandModule.activeViewRoot.
    readonly property alias panel: panel

    readonly property real targetHeight: root.active
        ? Config.notificationPanelHeight : 0

    property real reservedHeight: 0

    onTargetHeightChanged: {
        if (targetHeight > 0) {
            heightHold.stop();
            reservedHeight = targetHeight;
        } else {
            heightHold.restart();
        }
    }

    Timer {
        id: heightHold

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: {
            if (!root.active)
                root.reservedHeight = 0;
        }
    }

    NotificationPanel {
        id: panel

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: Config.notificationPanelWidth
        height: Config.notificationPanelHeight

        enabled: root.active
        opacity: root.active ? 1 : 0
        // Stay visible (just transparent) rather than dropping out below a
        // threshold: toggling `visible` tears down and rebuilds this item's
        // whole scene graph (text layout, the Flickable, the group repeater,
        // icons) on every open, landing a one-time hitch right at the start
        // of the grow animation. Opacity alone hides it just as well without
        // paying that cost on every toggle.
        visible: true
        scale: root.active ? 1 : 0.96

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animationDuration
                easing.type: Config.easingStandard
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Config.animationDuration
                easing.type: Config.easingStandard
            }
        }
    }
}
