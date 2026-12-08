import QtQuick

import "../../common"
import "../../../config"

// The assistant: the view the island shows while `IslandService.agentOpen`
// holds the pill.
//
// It says what it is and that nothing is answering yet, which is the whole of
// what it can honestly say today — and saying it *here* is the point. The
// control centre's header has a button that comes to this surface, and a
// control that looks live and silently does nothing is exactly what the action
// catalogue's third rule forbids (see ActionsCatalog). Dimming the way in would
// have said the wrong thing: a dim button means "not now", and this is "not
// built". So the button is live, it goes somewhere, and the somewhere is
// candid.
//
// An overlay rather than a cycle view — `IslandService.views` does not list it
// — so it is entered deliberately and left through the island's own back
// gesture, like every other surface that owns the pill.
//
// A compact row and not a panel, deliberately: there is nothing to lay out yet,
// so the pill morphs its width and keeps its height. A conversation is what
// changes that, and it changes three things together — this row becomes the
// transcript, the slot gains a `contentHeight` and paddings
// (IslandModule.agentSlot), and `agentOpen` grows a service beside it to hold
// the session, the way every other surface splits "which surface is showing"
// from "what is inside it" (DI-016).
Item {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6

        // Rows only manage x, so centre vertically against the taller icon
        Icon {
            y: (parent.height - height) / 2

            name: "ai"
            size: 14
        }

        Text {
            y: (parent.height - height) / 2

            font.bold: true
            font.pixelSize: 12
            color: Config.foregroundColor
            text: "Assistant"
        }

        // Dim, like every other "nothing is driving this" line in the island —
        // the two input placeholders in the control centre's grid read the same
        // way, and for the same reason
        Text {
            y: (parent.height - height) / 2

            font.pixelSize: 11
            color: Qt.alpha(Config.foregroundColor, 0.5)
            text: "No backend yet"
        }
    }

    Tooltip { text: "AI assistant · nothing is answering yet" }
}
