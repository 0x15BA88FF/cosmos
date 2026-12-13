import Quickshell
import Quickshell.Io
import QtQuick

// Read-only runtime introspection for the island, exposed over IPC.
//
// This exists because two separate investigations into island hover/input
// problems reached the wrong conclusion for want of instrumentation (see
// DI-019 in files/quickshell/DYNAMIC_ISLAND.md). Measuring is cheap; guessing is not.
//
// A Scope, not an Item: it must never be part of the scene graph. An item
// layered over the island's content intercepts pointer events even when it
// looks inert, which is the exact bug class this is here to diagnose (DI-008).
//
// Usage:
//   quickshell -c default ipc call islandDebug geom
//   quickshell -c default ipc call islandDebug scene 320 26
//   quickshell -c default ipc call islandDebug surfaces
//
// `scripts/island-probe.js` wraps these with the sweep helpers.
Scope {
    id: root

    // The window's content item; scene walks start here.
    required property Item sceneRoot

    // Callbacks returning what the host considers worth reporting, so the
    // knowledge of what matters lives with the thing that owns it.
    //
    // Functions, not bound object literals. A literal spanning this many live
    // properties produced a binding loop through the island's own layout, and
    // the warning then sat in the log where it hides real errors — which is
    // the exact failure mode DI-021 is about. Computing on demand also means a
    // debug probe adds no bindings at all to the thing it observes.
    property var describeState: null
    property var describeSurfaces: null
    property var describeRing: null

    IpcHandler {
        target: "islandDebug"

        // Window, panel and transition geometry.
        function geom(): string {
            return JSON.stringify(root.describeState ? root.describeState() : {});
        }

        // Which pill surfaces are currently realised, visible and interactive.
        // The invariant this checks: at most one surface is visible and in the
        // input path at any time.
        function surfaces(): string {
            return JSON.stringify(root.describeSurfaces ? root.describeSurfaces() : {});
        }

        // The keyboard ring of the surface currently showing: every target the
        // walk finds, in order, with its geometry in the panel's own
        // coordinates and the opt-ins it declares.
        //
        // A *fresh* walk rather than a readback of `keyboardItems`, which is
        // only refreshed while the island actually holds the keyboard — so
        // this answers "what would the arrows find here?" without the probe
        // needing to take focus away from whatever the user is typing in. And
        // it is the geometry the directional move reads (IslandModule's
        // moveSpatial maps every target into the pill), so "why did Right go
        // there?" is answerable from outside.
        function ring(): string {
            return JSON.stringify(root.describeRing ? root.describeRing() : {});
        }

        // Every item whose mapped bounds contain the given window-space point,
        // outermost first. Reports the properties that decide input delivery,
        // so "why does this control not respond?" is answerable directly.
        //
        // Descends into children even when the parent does not contain the
        // point: a child can live outside an unclipped parent's bounds.
        function scene(x: int, y: int): string {
            const out = [];

            function walk(item, depth) {
                if (!item)
                    return;

                const p = item.mapFromItem(null, x, y);
                if (p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height) {
                    out.push({
                        depth: depth,
                        kind: String(item).split("(")[0].split("_QML")[0],
                        name: item.objectName || "",
                        x: Math.round(item.x), y: Math.round(item.y),
                        w: Math.round(item.width), h: Math.round(item.height),
                        visible: item.visible,
                        // Effective enable, which is what input delivery uses.
                        enabled: item.enabled,
                        opacity: Math.round(item.opacity * 100) / 100,
                        z: item.z,
                        clip: item.clip === true,
                        // Unified hover state. A MouseArea reports
                        // containsMouse; components that observe hover with a
                        // HoverHandler expose it as `hovered` (buttons, cards)
                        // or `tooltipOpen` (MetricGauge). HoverHandler itself
                        // is not an Item and so never appears in this walk,
                        // which is why the item's own published state is the
                        // only thing worth reading here.
                        hover: item.containsMouse !== undefined ? item.containsMouse
                            : item.hovered !== undefined ? item.hovered
                            : item.tooltipOpen !== undefined ? item.tooltipOpen
                            : null,
                        hoverKind: item.containsMouse !== undefined ? "containsMouse"
                            : item.hovered !== undefined ? "hovered"
                            : item.tooltipOpen !== undefined ? "tooltipOpen"
                            : null,
                        hoverEnabled: item.hoverEnabled === undefined
                            ? null : item.hoverEnabled
                    });
                }

                for (let i = 0; i < item.children.length; i++)
                    walk(item.children[i], depth + 1);
            }

            walk(root.sceneRoot, 0);
            return JSON.stringify(out);
        }

        // Scene-space bounds of a named item, for comparing what the user sees
        // against where input actually lands. Items opt in with an objectName.
        function bounds(name: string): string {
            let hit = null;

            function walk(item) {
                if (!item || hit)
                    return;

                if (item.objectName === name) {
                    const p = item.mapToItem(null, 0, 0);
                    hit = {
                        name: name,
                        sceneX: Math.round(p.x), sceneY: Math.round(p.y),
                        w: Math.round(item.width), h: Math.round(item.height),
                        iw: Math.round(item.implicitWidth),
                        ih: Math.round(item.implicitHeight),
                        visible: item.visible, enabled: item.enabled,
                        opacity: Math.round(item.opacity * 100) / 100
                    };
                    return;
                }

                for (let i = 0; i < item.children.length; i++)
                    walk(item.children[i]);
            }

            walk(root.sceneRoot);
            return JSON.stringify(hit);
        }
    }
}
