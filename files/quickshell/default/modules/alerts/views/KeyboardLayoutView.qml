import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// The keyboard-layout alert: the pill that pops when the active keyboard
// layout changes, e.g. after a switch inside Hyprland or a layout toggle
Item {
    id: root

    readonly property string layout: KeyboardService.layout

    // The last announced layout; the first read seeds the baseline so a
    // shell that starts already switched does not count as a change
    property string lastLayout: ""
    property bool seeded: false

    // A layout change is an event: pushing the already-showing card revives
    // it in place with a fresh lifespan
    Connections {
        target: KeyboardService

        function onLayoutChanged() {
            const layout = root.layout;

            if (!root.seeded) {
                root.seeded = true;
                root.lastLayout = layout;
                return;
            }

            if (root.lastLayout === layout)
                return;

            root.lastLayout = layout;
            AlertService.push("keyboard-layout");
        }
    }

    // The keyboard-layout alert's card content: a one-liner that fills the shared alert width
    Component {
        id: layoutCard

        RowLayout {
            spacing: 8

            Icon {
                name: "keyboard"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Keyboard Layout"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.layout || "English (US)"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted:
        AlertService.register("keyboard-layout", layoutCard, AlertService.low);
}
