import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// The kanata alert: pops when the keyboard remapper is toggled on or off,
// so a gaming session dropping tap-hold remapping (or restoring it) gets
// the same confirmation any other quick toggle does
Item {
    id: root

    readonly property bool active: KanataService.active

    property bool lastActive: false
    property bool seeded: false

    Connections {
        target: KanataService

        function onActiveChanged() {
            const active = root.active;

            if (!root.seeded) {
                root.seeded = true;
                root.lastActive = active;
                return;
            }

            if (root.lastActive === active)
                return;

            root.lastActive = active;
            AlertService.push("kanata");
        }
    }

    Component {
        id: kanataCard

        RowLayout {
            spacing: 8

            Icon {
                name: "keyboard"
                size: 16
                color: root.active ? Config.greenColor : Config.foregroundColor
                opacity: root.active ? 1 : 0.45
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Kanata"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.active ? "On" : "Off"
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
        AlertService.register("kanata", kanataCard, AlertService.low);
}
