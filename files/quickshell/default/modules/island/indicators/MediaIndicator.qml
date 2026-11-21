import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    readonly property real artInset: 4
    readonly property real ringWidth: 2.5
    readonly property bool hasPlayer: MediaService.player !== null

    property real shown: MediaService.progress
    Behavior on shown { NumberAnimation { duration: 500 } }

    implicitWidth: 24
    implicitHeight: 24

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: Qt.alpha(Config.foregroundColor, 0.2)
            strokeWidth: root.ringWidth
            fillColor: "transparent"

            PathAngleArc {
                centerX: 12; centerY: 12
                radiusX: 11; radiusY: 11
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeColor: MediaService.hasProgress ? Config.foregroundColor : "transparent"
            strokeWidth: root.ringWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 12; centerY: 12
                radiusX: 11; radiusY: 11
                startAngle: -90
                sweepAngle: 360 * root.shown
            }
        }
    }

    Icon {
        id: emptyIcon
        name: "eighth-note"
        size: 20
        anchors.centerIn: parent
        scale: 0.55
        opacity: root.hasPlayer ? 0 : 0.55

        Behavior on opacity { NumberAnimation { duration: 200 } }
    }

    ClippingRectangle {
        anchors.centerIn: parent
        width: root.width - root.artInset * 2
        height: width
        radius: width / 2
        color: Qt.alpha(Config.foregroundColor, 0.25)
        opacity: root.hasPlayer ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 200 } }

        Image {
            anchors.fill: parent
            source: MediaService.artUrl
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(64, 64)
            opacity: status === Image.Ready ? 1 : 0

            Behavior on opacity { NumberAnimation { duration: 200 } }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: MediaService.playing ? 0 : 0.6

            Behavior on opacity { NumberAnimation { duration: 200 } }
        }

        Row {
            anchors.centerIn: parent
            spacing: 2.5
            opacity: MediaService.playing ? 0 : 1

            Behavior on opacity { NumberAnimation { duration: 200 } }

            Repeater {
                model: 2

                Rectangle {
                    width: 2
                    height: 7
                    radius: 1
                    color: "white"
                }
            }
        }
    }

    Tooltip {
        // "Artist – Title", falling back to whichever is known
        text: {
            if (!root.hasPlayer)
                return "No media playing";

            const artist = MediaService.trackArtist;
            const title = MediaService.trackTitle;
            if (artist === "" && title === "")
                return MediaService.playing ? "Media playing" : "Media paused";
            if (artist === "")
                return title;
            return title === "" ? artist : artist + " – " + title;
        }
    }
}
