import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// Placeholder for the Pomodoro view — a focus ring, its phase and the session markers.
//
// The pager needs all five pages to exist before any of them is finished (the
// dots count them, and the strip lays them out at one page height each), so
// each view lands in its own file in turn. This one is next; it is a label
// rather than a stub control so there is nothing here to mistake for working.
Item {
    id: root

    Text {
        anchors.centerIn: parent

        text: "Pomodoro"
        font.pixelSize: 13
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
