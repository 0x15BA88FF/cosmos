pragma Singleton

import Quickshell
import QtQuick

// The one active tooltip request.
//
// There is one cursor, so at most one tooltip can be wanted at a time. That
// makes a single shared request far simpler than the previous arrangement,
// where every Tooltip owned a bubble and reparented it into the window on
// show: each control had to solve positioning, clipping escape and lifetime
// for itself, and the bubble could outlive its owner (hence the explicit
// destroy in Component.onDestruction).
//
// Now a Tooltip only says "I am hovered, here is what to show"; a single
// OverlayLayer renders it, above the panel and outside its clip. See
// modules/common/Tooltip.qml and modules/island/OverlayLayer.qml.
Singleton {
    id: root

    // The hovered control's own item. The overlay maps from this to place the
    // bubble, so it must be the item the tooltip describes, not the Tooltip
    // helper (which is deliberately zero-sized).
    property Item source: null

    // Plain text content. Ignored when `content` is set.
    property string text: ""

    // Optional rich content, for tooltips that are more than one line — the
    // status view's meters show a title plus a key/value grid.
    property Component content: null

    // Preferred gap between the control and the bubble, also kept from the
    // window edges when clamping.
    property int margin: 6

    // Claim the tooltip. Last hover wins: moving between adjacent controls
    // replaces the request rather than queueing, which matches what a cursor
    // can actually do.
    function request(item, plainText, contentComponent, gap) {
        // A null source has nothing to anchor to, and accepting one would also
        // make `source === item` true for every other idle caller
        if (!item)
            return;

        root.source = item;
        root.text = plainText ?? "";
        root.content = contentComponent ?? null;
        root.margin = gap ?? 6;
    }

    // Give up the tooltip, but only if this caller still owns it. Guarded so a
    // control that loses hover *after* its neighbour claimed the tooltip
    // cannot cancel the neighbour's bubble.
    function release(item) {
        if (item && root.source === item)
            root.clear();
    }

    function clear() {
        root.source = null;
        root.text = "";
        root.content = null;
    }
}
