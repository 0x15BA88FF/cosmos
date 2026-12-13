import QtQuick
import QtQuick.Layouts

import "../../config"

// Rich tooltip content: an accented title over a two-column key/value grid.
// Hand this to a Tooltip's `content` through a Component:
//
//     Tooltip {
//         content: Component {
//             TooltipRows {
//                 title: "CPU"
//                 accent: "#ff5a1f"
//                 rows: [{ k: "Usage", v: "23%" }, { k: "Cores", v: 8 }]
//             }
//         }
//     }
//
// Extracted when the status *indicator* wanted the same readout the status
// *meters* already had (RULES.md L1: extract on second use).
ColumnLayout {
    id: card

    // Shown uppercased, in `accent`
    property string title: ""
    property color accent: Config.foreground

    // [{ k, v }, ...]. A row whose `v` is empty is dropped, so a caller can
    // build the list with conditional entries and not worry about holes.
    property var rows: []

    // Stops a narrow readout collapsing to the width of its title
    property real minContentWidth: 150

    spacing: 6
    implicitWidth: Math.max(card.minContentWidth, grid.implicitWidth)

    // Flattened to [k, v, k, v, ...] for the grid's Repeater: a GridLayout
    // fills left-to-right, so alternating cells give the two columns.
    readonly property var flat: {
        const out = [];
        for (let i = 0; i < card.rows.length; i++) {
            const row = card.rows[i];
            if (!row)
                continue;
            const value = row.v === undefined || row.v === null ? "" : String(row.v);
            if (value === "")
                continue;
            out.push(String(row.k));
            out.push(value);
        }
        return out;
    }

    Text {
        text: card.title.toUpperCase()
        color: card.accent
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 0.08
        visible: card.title !== ""
    }

    GridLayout {
        id: grid

        columns: 2
        columnSpacing: 16
        rowSpacing: 1
        Layout.fillWidth: true

        Repeater {
            model: card.flat

            Text {
                required property string modelData
                required property int index

                text: modelData
                font.pixelSize: 12
                // Keys are dimmed, values are not — the muted/foreground
                // pairing, rather than white against a grey nobody else used
                color: index % 2 ? Config.foreground : Config.mutedForeground
                Layout.fillWidth: index % 2 === 0
                Layout.alignment: index % 2 ? Qt.AlignRight : Qt.AlignLeft
            }
        }
    }
}
