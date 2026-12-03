import QtQuick

import "../../services"

// Hover tooltip. Declared inside any control:
//
//     IconButton {
//         onClicked: ...
//         Tooltip { text: "Power" }
//     }
//
// After the show delay it asks TooltipService to display `text` (or `content`)
// anchored to the host control; a single OverlayLayer renders it above the
// panel, outside its clip.
//
// Two things about this component are deliberate and should not be "tidied":
//
//  1. **It is zero-sized and draws nothing.** It used to fill its host and
//     carry a hover-only MouseArea at z: 1. A hover-accepting MouseArea
//     consumes the hover event, so that layer silently stole hover from the
//     control it was annotating: host hover tints and `cursorShape` never
//     engaged, and whichever of the two was declared last won (DI-009). With
//     no bounds, this item cannot intercept anything.
//
//  2. **The HoverHandler is attached to the host, imperatively, in
//     Component.onCompleted.** Three variants were measured:
//
//       - handler on a host-sized Tooltip item: tooltip fires, but the item
//         itself becomes the blocking layer — the host's MouseArea reads
//         containsMouse=false. No better than before.
//       - `parent: root.host` as a declarative binding: the handler never
//         fires at all. At construction `root.parent` is not yet assigned, so
//         the binding resolves to null first and the handler is not
//         registered with the host when it later becomes available.
//       - assignment in `Component.onCompleted` (this): the handler fires and
//         the host's MouseArea keeps `containsMouse=true`. A HoverHandler does
//         not consume hover and is reached even when a hover-accepting
//         MouseArea descendant sits above it.
//
//     So the assignment must be imperative and must happen after the parent
//     chain exists. Do not "simplify" it back into a binding.
Item {
    id: root

    // Text carried by the bubble. Ignored when `content` is set.
    property string text: ""

    // Optional rich content for tooltips that are more than a line of text.
    // Rendered inside the shared bubble.
    property Component content: null

    // Hover time before the bubble appears
    property int showDelay: 500

    // Grace period before a lost hover actually hides the bubble.
    //
    // Qt Quick periodically re-validates hover for every handler in the
    // window — whenever sibling content relayouts, which on this island means
    // every time a live stat label changes width. That can toggle `hovered`
    // false and immediately back true while the cursor sits perfectly still.
    // Releasing on the first loss restarts the fade on every such blip, so a
    // bubble could never finish appearing. 200ms is well past a revalidation
    // blip and still reads as instant.
    property int hideDelay: 200

    // Gap between the control and the bubble
    property int margin: 6

    // Set false to suppress the tooltip without removing it (e.g. a control
    // that is present but inert).
    property bool active: true

    // The control this tooltip describes: this item's parent. The bubble is
    // positioned from it, so it is also what the overlay maps from.
    readonly property Item host: root.parent

    // No bounds, so this item can never intercept anything — see point 1.
    width: 0
    height: 0

    readonly property bool hovered: hover.hovered && root.active

    HoverHandler {
        id: hover

        enabled: root.active
    }

    // Attach to the host once the parent chain exists — see point 2. A
    // declarative `parent:` binding here does not work.
    Component.onCompleted: if (root.host) hover.parent = root.host

    onHoveredChanged: {
        if (root.hovered) {
            hideTimer.stop();
            // Already showing (the cursor blipped out and back): keep it up
            if (root.shown)
                return;

            // A zero-interval Timer is not a dependable "next tick" in QML,
            // so a no-delay tooltip publishes synchronously instead.
            if (root.showDelay <= 0)
                root.publish();
            else
                showTimer.restart();
        } else {
            showTimer.stop();
            hideTimer.restart();
        }
    }

    // Keep a shown bubble's content current while the cursor stays put — the
    // clock's date, a toggle's on/off wording and the media title all change
    // under a stationary cursor.
    onTextChanged: if (root.shown) root.publish()
    onContentChanged: if (root.shown) root.publish()

    // Guarded on `host` being real: without it, a Tooltip whose parent is not
    // yet assigned compares null === null against an idle service, concludes
    // it is the one on screen, and republishes itself on its next text change
    // — clobbering whatever tooltip genuinely was showing.
    readonly property bool shown:
        root.host !== null && TooltipService.source === root.host

    function publish(): void {
        if (!root.host)
            return;

        TooltipService.request(root.host, root.text, root.content, root.margin);
    }

    Timer {
        id: showTimer

        interval: root.showDelay
        // Guard: hover may already have been lost by the time this fires
        onTriggered: if (root.hovered) root.publish()
    }

    // Absorbs hover-revalidation blips — see hideDelay above
    Timer {
        id: hideTimer

        interval: root.hideDelay
        onTriggered: if (!root.hovered) TooltipService.release(root.host)
    }

    // A control destroyed mid-hover (a view swap, a tray toggle, an alert
    // expiring) must not leave its bubble on screen.
    Component.onDestruction: TooltipService.release(root.host)
}
