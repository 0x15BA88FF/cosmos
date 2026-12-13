import QtQuick
import QtQuick.Layouts

import "../../config"
import "../../services"

// Renders the active tooltip above the island panel and outside its clip.
//
// Why this exists: tooltips used to be children of the controls they describe,
// which put them inside the pill. A panel cannot both clip its content and let
// a child draw outside itself, so the pill switched `clip` off for the whole
// time the status view was up — which is what made the outgoing view visible
// 128px below the panel on every entry (DI-001). Moving annotation out of the
// panel lets the panel clip unconditionally.
//
// This layer must be a sibling of the panel, declared after it, and must never
// be given input-capable children: it spans the whole window, so anything
// hover- or click-accepting in here would intercept events meant for the panel
// (the DI-008 failure mode). The bubble below is `enabled: false` for that
// reason.
Item {
    id: root

    // Bumped by the host whenever the source item may have moved, since
    // mapToItem() is not reactive.
    property int revision: 0

    // Set while the panel is mid-transition. The control a tooltip describes
    // is sliding away, so the bubble hides rather than chasing it across the
    // conveyor (see files/quickshell/DYNAMIC_ISLAND.md).
    property bool suppressed: false

    // ---- latched request --------------------------------------------------
    //
    // The bubble renders from these, not from TooltipService directly, and
    // they are only *cleared* once the fade-out has finished.
    //
    // Binding straight to the service meant that releasing a tooltip set
    // `source` to null mid-fade: the anchor collapsed to (0,0), the content
    // emptied, the bubble shrank to its padding and the x clamp pinned it to
    // the window's left margin — so it spent its whole 250ms fade-out as a
    // small box at the far left of the island, which is exactly what it
    // looked like. Latching keeps the bubble where it was until it is gone.
    property Item latchedSource: null
    property string latchedText: ""
    property Component latchedContent: null

    readonly property bool wanted: TooltipService.source !== null && !root.suppressed

    // Only show once the content has actually been measured. A rich tooltip
    // arrives through a Loader, so for a frame its size is just the padding
    // and the x clamp would place that stub at the window edge — the same
    // flash as above, from the other direction.
    readonly property bool measured: root.latchedSource !== null
        && (root.latchedContent === null || richLoader.status === Loader.Ready)
        && bubble.implicitWidth > bubble.horizontalPadding * 2

    readonly property bool visibleNow: root.wanted && root.measured

    function latch(): void {
        root.latchedSource = TooltipService.source;
        root.latchedText = TooltipService.text;
        root.latchedContent = TooltipService.content;
    }

    Connections {
        target: TooltipService

        // A new request replaces the latch immediately, so moving between
        // adjacent controls repositions rather than fading out and back in.
        function onSourceChanged() {
            if (TooltipService.source !== null) {
                releaseTimer.stop();
                root.latch();
            } else {
                releaseTimer.restart();
            }
        }

        // Content can change under a stationary cursor (the clock's date, a
        // toggle's wording), so keep a shown bubble current.
        function onTextChanged() {
            if (TooltipService.source !== null)
                root.latchedText = TooltipService.text;
        }

        function onContentChanged() {
            if (TooltipService.source !== null)
                root.latchedContent = TooltipService.content;
        }
    }

    // Holds the latch through the fade-out, then drops it. Matches the fade
    // so the bubble is gone before its geometry is allowed to collapse.
    Timer {
        id: releaseTimer

        interval: Config.durationStandard + 20
        repeat: false
        onTriggered: {
            if (TooltipService.source !== null)
                return;

            root.latchedSource = null;
            root.latchedText = "";
            root.latchedContent = null;
        }
    }

    // Position recomputed when the source changes, when the host says the
    // layout moved, or when the bubble resizes.
    readonly property point anchor: {
        const tick = root.revision;
        return root.latchedSource
            ? root.latchedSource.mapToItem(root, 0, 0)
            : Qt.point(0, 0);
    }

    Rectangle {
        id: bubble

        // Never intercept input meant for the panel underneath
        enabled: false

        readonly property int gap: TooltipService.margin

        // Padding inside the bubble, around its label. Rich tooltips carry a
        // title and a key/value grid and want more room than a single line.
        readonly property int horizontalPadding: root.latchedContent ? 14 : 12
        readonly property int verticalPadding: root.latchedContent ? 12 : 8

        readonly property real contentWidth: root.latchedContent
            ? richLoader.implicitWidth : plain.implicitWidth
        readonly property real contentHeight: root.latchedContent
            ? richLoader.implicitHeight : plain.implicitHeight

        implicitWidth: contentWidth + horizontalPadding * 2
        implicitHeight: contentHeight + verticalPadding * 2
        width: implicitWidth
        height: implicitHeight

        radius: root.latchedContent ? 16 : 10
        color: Config.backgroundColor
        border.width: 1
        border.color: Qt.alpha(Config.foregroundColor,
                               root.latchedContent ? 0.12 : 0.2)

        // Centred under the control, flipped above when there is no room
        // below, and clamped so a control near an edge keeps its bubble on
        // screen.
        x: Math.max(gap, Math.min(
            root.anchor.x + ((root.latchedSource ? root.latchedSource.width : 0) - width) / 2,
            root.width - width - gap))
        y: {
            const h = root.latchedSource ? root.latchedSource.height : 0;
            const below = root.anchor.y + h + gap;
            return below + height <= root.height
                ? below
                : root.anchor.y - gap - height;
        }

        opacity: root.visibleNow ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity {
            NumberAnimation {
                duration: Config.durationStandard
                easing.type: Config.easingStandard
            }
        }

        Text {
            id: plain

            anchors.centerIn: parent
            visible: !root.latchedContent
            text: root.latchedText
            color: Config.foregroundColor
            font.pixelSize: 12
        }

        Loader {
            id: richLoader

            anchors.centerIn: parent
            // Unloaded when unused so a rich tooltip's content is not kept
            // alive behind every plain one
            active: root.latchedContent !== null
            sourceComponent: root.latchedContent
        }
    }
}
