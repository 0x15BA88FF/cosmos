import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.UPower

import "../../../config"
import "../../../services"
import "../../common"

// The power-profile alert: the pill that pops when the system's
// performance mode changes (Performance / Balanced / Power Saver, as
// reported by power-profiles-daemon). The card reads the current profile
// live, so a profile changing again while the card shows just updates it
// in place. The profile at startup is the baseline, never an event
Item {
    id: root

    readonly property int profile: PowerProfiles.profile

    function title() {
        return PowerProfile.toString(root.profile);
    }

    function icon() {
        if (root.profile === PowerProfile.Performance)
            return "zap";
        if (root.profile === PowerProfile.PowerSaver)
            return "leaf";
        return "scale";
    }

    function color() {
        if (root.profile === PowerProfile.Performance)
            return Config.amberColor;
        if (root.profile === PowerProfile.PowerSaver)
            return Config.greenColor;
        return Config.blueColor;
    }

    // The profile alert's card content: a one-liner that fills the shared alert width
    Component {
        id: profileCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.icon()
                size: 16
                color: root.color()
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.title()
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "power profile"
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
        AlertService.register("power-profile", profileCard, AlertService.low);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-power-profile"

        // quickshell ipc call alert-power-profile display
        function display(): void {
            AlertService.push("power-profile");
        }
    }

    // Fire on every effective profile change after the daemon's first
    // sync. The sync arrives asynchronously after connect — the profile
    // reads its default until then — so it is a state, not an event, and
    // seeds the baseline instead of firing
    property int previousProfile: PowerProfile.Balanced

    property bool baselineSet: false

    onProfileChanged: {
        if (root.previousProfile === root.profile)
            return;

        if (!root.baselineSet) {
            root.baselineSet = true;
            root.previousProfile = root.profile;
            return;
        }

        root.previousProfile = root.profile;
        AlertService.push("power-profile");
    }
}
