import QtQuick

import "../../../config"

// The two-column tile layout a settings page in the control centre is, as a
// container its tiles place themselves in.
//
// A page declares one of these and gives each tile a slot number:
//
//     ControlTileGrid {
//         id: grid
//
//         ControlToggle { x: grid.cellX(0); y: grid.cellY(0); width: grid.cellWidth ... }
//
// Which is placement by arithmetic in a plain `Item`, *not* a `Grid` or a
// `Column` of `Row`s, and that is deliberate twice over.
//
// A positioner skips children that are not visible, so a tile hidden for
// missing hardware would pull every tile after it up a slot and reflow the page
// under the cursor. (The island has been bitten by the same thing from the other
// direction twice — see the note on ClockView's pager, and the emoji grid in the
// refactor log. A fixed layout has nothing to negotiate and cannot decline to
// run.) A `Grid` would also negotiate its own column widths, which means one
// long SSID widening its column and narrowing the other, where the whole reason
// the status lines elide is that each cell is plainly half the page.
//
// The arithmetic was ControlView's (`slotX`/`slotY`, with a page term folded in)
// while there was one grid that paged sideways. There are two pages now, each
// its own component, so it is here — the second use, which is where a thing gets
// extracted and not before (RULES.md L1).
Item {
    id: root

    // Half the page, less the gap between the columns. Published because every
    // tile has to be told its width: the cell is a *layout* fact and a tile only
    // knows its own height.
    readonly property real cellWidth:
        (root.width - Config.controlTileGap) / 2

    function cellX(slot: int): real {
        return (slot % 2) * (root.cellWidth + Config.controlTileGap);
    }

    function cellY(slot: int): real {
        return Math.floor(slot / 2) * (Config.controlTileHeight + Config.controlTileGap);
    }

    // Top-aligned at the page's own height rather than sized to the tiles in
    // it, because every page in this panel is exactly as tall as every other
    // (Config.controlPageHeight) — a page with six tiles ends one row early and
    // the sliders below it do not move. That is the rule the whole panel's
    // layout rests on.
    implicitHeight: Config.controlPageHeight
}
