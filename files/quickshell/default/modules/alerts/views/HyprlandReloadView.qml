import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Hyprland-reload alert: the pill that pops when a `hyprctl reload`
// run through the shell finishes — success pops the green card, a non-zero
// exit pops the red one. Useful while live-editing the Hyprland config
Item {
    id: root

    // Whether the last reload attempt finished cleanly
    property bool reloaded: false

    // The reason the last reload failed; empty on success
    property string error: ""

    Process {
        id: reload

        command: [
            "hyprctl",
            "reload",
        ]

        running: false

        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0) {
                root.reloaded = true;
                root.error = "";
                AlertService.beginClose("hyprland-reload-failed");
                AlertService.push("hyprland-reload-ok");
            } else {
                root.reloaded = false;
                root.error = "hyprctl reload exited with code " + exitCode;
                AlertService.beginClose("hyprland-reload-ok");
                AlertService.push("hyprland-reload-failed");
            }
        }
    }

    // Namespaced under hyprland-reload so it never collides with other
    // modules or other alerts' subjects
    IpcHandler {
        target: "hyprland-reload"

        // quickshell ipc call hyprland-reload reload
        function reload(): void {
            if (reload.running)
                return;

            reload.command = [
                "hyprctl",
                "reload",
            ];
            reload.running = true;
        }
    }

    // The reload-success alert's card content: a one-liner that fills the shared alert width
    Component {
        id: reloadedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "rotate-ccw"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Hyprland Reloaded"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "config applied"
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

    // The reload-failed alert's card content: a one-liner that fills the shared alert width
    Component {
        id: failedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "rotate-ccw"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Hyprland Reload Failed"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.error || "reload failed"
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

    Component.onCompleted: {
        AlertService.register("hyprland-reload-ok", reloadedCard, AlertService.low);
        AlertService.register("hyprland-reload-failed", failedCard, AlertService.low);
    }
}
