import QtQuick
import Quickshell.Io

import "../../config"
import "../../services"

// The alert / OSD stack: cards that appear when something happens (a
// notification, the charger being plugged, volume changes, ...) and close
// themselves after a short lifespan. Cards are ordered by priority (see
// AlertService) and every motion falls out of the cards animating their own
// height: a card opening grows from nothing and pushes the ones below down,
// a closing one collapses and lets them rise back up
//
// Lives inside IslandModule so the island and the alerts share one window
// and one arrangement: the stack takes the island's spot while it is hidden
// and sits below it while it shows
Item {
    id: stack

    readonly property int spacing: 8

    width: contentWidth
    height: contentHeight

    // Bumped whenever the set of cards changes — or a card's target size
    // changes — so the layout bindings below re-read the model instead of
    // relying on stale delegate indices
    property int layoutTick: 0

    // Repeater.itemAt() returns null for a row whose delegate is not created
    // yet or is being torn down, and these expressions re-run on every set
    // change. An unguarded dereference throws mid-binding, which abandons the
    // evaluation and leaves a stale stack height behind (DI-015).
    function cardAt(i) {
        return repeater.itemAt(i) ?? null;
    }

    // Width of the alert cards. AlertCard owns the shared card width, so
    // this simply follows the widest live card.
    readonly property int contentWidth: {
        const tick = stack.layoutTick; // keeps this fresh across set changes
        let width = 0;
        for (let i = 0; i < repeater.count; i++) {
            const card = stack.cardAt(i);
            if (card)
                width = Math.max(width, card.width);
        }
        return width;
    }

    // Total animated height of the stack
    readonly property int contentHeight: {
        const tick = stack.layoutTick; // keeps this fresh across set changes
        let height = 0;
        for (let i = 0; i < repeater.count; i++) {
            const card = stack.cardAt(i);
            if (!card)
                continue;
            if (height > 0)
                height += stack.spacing;
            height += card.height;
        }
        return height;
    }

    // Height the stack will occupy once every card finishes opening:
    // computed from cards' implicit (target) heights instead of their
    // animated ones. The island window sizes itself from this (see
    // IslandModule.implicitHeight) so the Wayland surface is never resized
    // per animation frame — that resyncs buffers with the compositor on
    // every frame and stutters everything the window shows. The visible
    // grow still plays through contentHeight
    readonly property int targetContentHeight: {
        const tick = stack.layoutTick; // keeps this fresh across set changes
        let height = 0;
        for (let i = 0; i < repeater.count; i++) {
            const card = stack.cardAt(i);
            if (!card)
                continue;
            if (height > 0)
                height += stack.spacing;
            height += card.implicitHeight;
        }
        return height;
    }

    // y of the card with the given key: the sum of everything above it
    function yFor(key) {
        const tick = stack.layoutTick; // keeps this fresh across set changes
        let y = 0;
        for (let i = 0; i < repeater.count; i++) {
            const card = stack.cardAt(i);
            if (!card)
                continue;
            if (card.key === key)
                break;
            y += card.height + stack.spacing;
        }
        return y;
    }

    Connections {
        target: AlertService.model

        function onRowsInserted() { stack.layoutTick++; }
        function onRowsRemoved() { stack.layoutTick++; }
    }

    // Alert lifecycle IPC: dismiss a single card or clear the whole stack.
    // Alert content is owned by each alert itself (see modules/alerts),
    // not by a generic push API
    IpcHandler {
        target: "alerts"

        function dismiss(key: string): void { AlertService.beginClose(key); }

        function clear(): void { AlertService.clear(); }

        // Currently stacked card keys, highest priority first; handy for
        // checking a transition from a script without looking at the screen
        function list(): string {
            const keys = [];
            for (let i = 0; i < AlertService.model.count; i++)
                keys.push(AlertService.model.get(i).key);
            return keys.join(", ");
        }
    }

    Repeater {
        id: repeater

        model: AlertService.model

        // The stack owns the arrangement — it centers each card and places
        // it at its slot in the stack — while the card owns everything else
        AlertCard {
            x: (stack.width - width) / 2
            y: stack.yFor(key)

            // A card whose content outgrows itself (a second line arriving,
            // a title changing) reticks the layout so the target height the
            // window is sized from follows along
            onImplicitHeightChanged: stack.layoutTick++
        }
    }
}
