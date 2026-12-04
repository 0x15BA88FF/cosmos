import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    readonly property int size: 24

    // Workspace data (groups, rows, critical state) lives in
    // WorkspacesService; this view only renders it
    readonly property var workspaceRows: WorkspacesService.workspaceRows

    implicitWidth: row.implicitWidth
    implicitHeight: 24

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2

        // Overview button: opens the launcher for now, overview
        // functionality comes later. On the base view, since from the
        // workspaces row what is wanted next is as likely to be a window or an
        // action as an application
        IconButton {
            icon: "layout-grid"

            onClicked: IslandService.openLauncher("", false)

            Tooltip { text: "Overview" }
        }

        // Workspace indicators grouped per monitor: monitor label row (when
        // multiple monitors), then that monitor's special and regular
        // workspaces, with a small divider between consecutive monitor groups
        Repeater {
            model: root.workspaceRows

            Item {
                id: slot
                required property var modelData

                // Workspace rows carry the Hyprland workspace; other rows don't
                readonly property var w: slot.modelData.workspace ?? null

                width: slot.modelData.type === "monitor" ? (monitorLabel.implicitWidth + 6)
                    : slot.modelData.type === "divider" ? 12
                    : 24
                height: 24

                // Small label for the monitor when workspaces are divided per monitor
                Text {
                    id: monitorLabel
                    visible: slot.modelData.type === "monitor"
                    text: slot.modelData.monitor ?? ""
                    font.pixelSize: 9
                    color: Qt.alpha(Config.foregroundColor, 0.55)
                    anchors.centerIn: parent
                }

                // Small vertical divider between monitor groups
                Rectangle {
                    visible: slot.modelData.type === "divider"
                    anchors.centerIn: parent
                    width: 2
                    height: 12
                    radius: 1
                    color: Qt.alpha(Config.foregroundColor, 0.35)
                }

                // Workspace indicator: dot when inactive, circle with label
                // when the workspace is active
                Rectangle {
                    id: indicator
                    visible: slot.modelData.type === "workspace"
                    anchors.centerIn: parent
                    width: WorkspacesService.isEmpty(slot.w) ? 8 : 24
                    height: WorkspacesService.isEmpty(slot.w) ? 8 : 24
                    radius: (WorkspacesService.isEmpty(slot.w) ? 8 : 24) / 2
                    color: WorkspacesService.isCritical(slot.w) ? Config.dangerColor
                        : WorkspacesService.isActive(slot.w) ? Config.foregroundColor
                        : Qt.alpha(Config.foregroundColor, 0.35)

                    Behavior on width { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
                    Behavior on height { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
                    Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
                }

                // Label inside the circle; only workspaces with windows get one
                Text {
                    visible: slot.modelData.type === "workspace" && !WorkspacesService.isEmpty(slot.w)
                    anchors.centerIn: parent
                    text: slot.modelData.label ?? ""
                    font.pixelSize: 11
                    color: WorkspacesService.isActive(slot.w)
                        ? (WorkspacesService.isCritical(slot.w) ? Config.foregroundColor : Config.backgroundColor)
                        : Config.foregroundColor
                }

                MouseArea {
                    visible: slot.modelData.type === "workspace"
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        IslandService.interact();
                        slot.w.activate();
                    }
                }

                // Tooltip naming the workspace and its state; only
                // workspace rows, not monitor labels or dividers
                Tooltip {
                    visible: enabled
                    enabled: slot.modelData.type === "workspace"
                    text: WorkspacesService.tooltip(slot.w)
                }
            }
        }
    }
}
