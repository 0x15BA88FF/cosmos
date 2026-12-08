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

    // ---- how tall the grid is -------------------------------------------
    //
    // **Exactly its own rows**, so the panel is as tall as what it is showing
    // and no taller. A five-tile page is three rows and a seven-tile page is
    // four, and the panel's height follows — which is what makes the sliders
    // sit directly under the last row of tiles rather than under a row of
    // nothing.
    //
    // The row count is *counted*, not declared: the tiles are this item's only
    // children, so a page adds one and the arithmetic follows. A number to keep
    // in step by hand would be a number to get wrong.
    //
    // This replaced a fixed `Config.controlPageHeight`, and the thing that
    // bought is worth naming because it was the panel's stated rule: every page
    // used to be the same height so that *nothing below the pager moved when
    // the page changed*. The sliders now move when you change tabs. That is a
    // deliberate trade — asked for, and the panel animates between the two
    // heights on the pill's own duration, so it reads as the surface resizing
    // rather than as the controls jumping. What makes it safe is that the height
    // stays a **step function of which page is showing** (see
    // ControlView.pageHeight): the pill's `Behavior on height` animates it, and
    // nothing reads the animated value back as a layout input — which is the
    // trap DI-004 and DI-020 are both about.
    readonly property int tileRows: Math.ceil(root.children.length / 2)

    implicitHeight: root.tileRows > 0
        ? root.tileRows * Config.controlTileHeight
          + (root.tileRows - 1) * Config.controlTileGap
        : 0
}
