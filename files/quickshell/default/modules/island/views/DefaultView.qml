import QtQuick
import QtQuick.Layouts

import "../indicators"

RowLayout {
    id: root

    readonly property int groupGap: 18

    spacing: 0

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.groupGap
        spacing: 4

        SystemStatusIndicator { Layout.alignment: Qt.AlignVCenter }
        MediaIndicator { Layout.alignment: Qt.AlignVCenter }
    }

    TimeIndicator { Layout.alignment: Qt.AlignVCenter }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.groupGap
        spacing: 4

        ConnectivityIndicator { Layout.alignment: Qt.AlignVCenter }
        NotificationIndicator { Layout.alignment: Qt.AlignVCenter }
    }
}
