import QtQuick
import QtQuick.Effects

import "../../config"
import "../../services"

// The floating stack of arriving notifications: the toasts. Newest first; the
// service caps the list and removes a card when it is dismissed or its timer
// expires.
//
// This is an *alert surface*, not an island view. It is a sibling of the pill
// that hangs in the same region the OSD/alert cards use — below the island
// while it is open, in its place while it is closed — and an arriving
// notification does not open, widen, morph or otherwise disturb the island
// (DI-041). It used to live inside the pill, which meant every notification
// hijacked whatever the island was showing and forced it on screen.
//
// Each card carries its own background, border, radius and shadow, so the
// stack is cards floating over the desktop rather than cards inside a box.
// The notification *centre* is the opposite by design: a real surface the pill
// morphs into, where the cards sit on a panel with a header and a scrollbar.
Item {
    id: root

    readonly property bool active: NotificationService.toastActive

    // Width of a toast card, and so of the stack. The cards are the whole
    // surface now, so this is the card width directly — there is no pill
    // padding around them any more.
    readonly property int cardWidth: Config.notificationToastWidth

    // Bumped whenever the set of toasts changes — or a card's target size
    // changes — so the target height below re-reads the delegates instead of
    // holding a stale sum. Same arrangement AlertStack uses.
    property int layoutTick: 0

    // The height the stack will settle at, measured from the cards' own
    // *implicit* heights and never their animated ones. A card plays its exit
    // by giving its height back over a quarter-second (NotificationCard), and
    // a reservation that followed those live heights would resize the layer
    // surface on every frame of it — a buffer resync with the compositor per
    // frame, which stutters everything the window is showing (DI-003). The
    // implicit heights only change when the set does, so the surface resizes
    // once per change and the motion plays out inside the room it already has.
    readonly property real targetContentHeight: {
        const tick = root.layoutTick; // keeps this fresh across set changes

        // This binding is evaluated once before the Column below it — and so
        // the Repeater inside it — has been built, where naming the id is a
        // ReferenceError rather than a null.
        const rows = typeof repeater !== "undefined" ? repeater : null;
        if (!rows)
            return 0;

        let height = 0;
        for (let i = 0; i < rows.count; i++) {
            // itemAt() is null for a delegate that is not built yet or is
            // being torn down, and this re-runs on every set change (DI-015)
            const slot = rows.itemAt(i);
            if (!slot)
                continue;
            if (height > 0)
                height += Config.notificationCardSpacing;
            height += slot.implicitHeight;
        }
        return height;
    }

    // The room the island window should reserve for this stack. Held across
    // the close so the Wayland surface resizes once, after the cards have
    // gone, rather than on the frame the last toast disappears: resizing a
    // layer surface forces a buffer resync with the compositor and reads as a
    // jolt in everything the window is showing.
    readonly property real targetHeight:
        root.active ? root.targetContentHeight : 0
    property real reservedHeight: 0

    implicitWidth: root.cardWidth
    width: root.implicitWidth

    // Only ever as tall as the cards actually are — deliberately *not* the
    // held reservation above. This item's geometry is tracked directly by the
    // island window's input region (IslandModule.mask), so a height held open
    // through the close would leave a patch of screen swallowing clicks for
    // the length of the animation after the toasts were already gone.
    //
    // Which is also why it drops to nothing the moment the stack goes
    // inactive rather than when the cards are destroyed: the centre opening
    // fades them out over a quarter-second (NotificationService.toastClear),
    // and for that quarter-second they are a picture, not a target. They are
    // free to draw outside this item while they finish — nothing here clips.
    implicitHeight: root.active ? column.implicitHeight : 0
    height: root.implicitHeight

    onTargetHeightChanged: {
        if (root.targetHeight > 0) {
            heightHold.stop();
            root.reservedHeight = root.targetHeight;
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

    Column {
        id: column

        width: root.cardWidth
        spacing: Config.notificationCardSpacing

        // The whole stack dissolves when it stops being the surface in play —
        // which is the centre opening, since that is what takes the toasts
        // over. A card leaving on its own fades and collapses individually
        // (NotificationCard); this is the stack as a whole going away.
        opacity: root.active ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animationDuration
                easing.type: Config.easingStandard
            }
        }

        Repeater {
            id: repeater

            model: NotificationService.toasts

            onItemAdded: root.layoutTick++
            onItemRemoved: root.layoutTick++

            // The card is wrapped so its drop shadow can sit *behind* it,
            // which a child of the card could not do.
            delegate: Item {
                id: slot

                required property var modelData

                implicitWidth: column.width
                implicitHeight: card.implicitHeight
                width: slot.implicitWidth
                height: card.height

                // A card that outgrows itself — a preview image finishing its
                // load, a body arriving — reticks the layout so the room the
                // window reserves follows along
                onImplicitHeightChanged: root.layoutTick++

                RectangularShadow {
                    anchors.fill: card
                    radius: card.radius

                    // Follows the card through a swipe. `anchors.fill` tracks
                    // the card's geometry, and a Translate transform does not
                    // change that — so the shadow stayed parked where the card
                    // started while the card slid out from under it, which read
                    // as the card tearing away from its own shadow (DI-042).
                    // Mirroring the transform and the fade keeps the two locked
                    // together through the whole gesture.
                    transform: Translate { x: card.dragX }
                    opacity: card.opacity

                    color: Qt.rgba(0, 0, 0, 0.45)
                    blur: 16
                    spread: 2
                    offset: Qt.vector2d(0, 6)
                    antialiasing: true
                }

                NotificationCard {
                    id: card

                    width: slot.width
                    notification: slot.modelData
                    toast: true

                    // Dismissal and expiry both run through the card's exit
                    // and are applied by the service at the end of it (see
                    // NotificationCard, NotificationService.closingIds) —
                    // there is nothing for the stack to do about either
                }
            }
        }
    }
}
