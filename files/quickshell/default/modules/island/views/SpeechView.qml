import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// Speech-to-text: the view a session shows while IslandService holds the
// island open — the transcript fills it, and the stop button ends the
// session. A real transcript binds to the speech service later
Item {
    id: root

    readonly property int size: 24

    implicitWidth: 224
    implicitHeight: 40

    // The text being transcribed, filled as words land
    property string transcript: ""

    Row {
        id: row

        anchors.fill: parent
        spacing: 4

        // The transcript, with a dim listening hint until the first words
        // arrive
        Text {
            width: row.width - stopButton.width - row.spacing
            text: root.transcript || "Listening…"
            color: root.transcript ? Config.foregroundColor
                : Qt.alpha(Config.foregroundColor, 0.5)
            font.pixelSize: 11
            elide: Text.ElideMiddle
        }

        // Ends the held session
        IconButton {
            id: stopButton

            icon: "square"
            buttonColor: Config.dangerColor

            onClicked: {
                IslandService.interact();
                IslandService.stopSpeech();
            }

            Tooltip { text: "Stop speech to text" }
        }
    }
}
