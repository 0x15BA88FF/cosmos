import QtQuick
import QtQuick.Layouts

import "../indicators"
import "../../../services"

RowLayout {
    id: root

    readonly property int groupGap: 4

    spacing: 0

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.groupGap
        spacing: 4

        SystemStatusIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.openStatus()
        }

        MediaIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: {
                IslandService.interact();
                IslandService.expandMedia();
            }
        }
    }

    TimeIndicator {
        Layout.alignment: Qt.AlignVCenter
        Layout.fillWidth: true
        onClicked: IslandService.interact()
    }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.groupGap
        spacing: 4

        ConnectivityIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.interact()
        }

        NotificationIndicator {
            Layout.alignment: Qt.AlignVCenter
            onClicked: {
                NotificationService.togglePanel();
                IslandService.interact();
            }
        }
    }
}
