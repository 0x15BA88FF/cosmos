import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    signal clicked()

    readonly property real artInset: 4
    readonly property real ringWidth: 2.5
    readonly property bool hasPlayer: MediaService.player !== null

    property bool revealActive: false
    readonly property real progressTarget: MediaService.progress
    property real shown: 0

    // The ring eases toward the current track position. Opening the island
    // replays the sweep from empty instead of snapping to the current value.
    NumberAnimation {
        id: progressAnim
        target: root
        property: "shown"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    function tweenTo(value) {
        progressAnim.stop();
        progressAnim.from = root.shown;
        progressAnim.to = Math.max(0, Math.min(1, value));
        progressAnim.start();
    }

    function reveal() {
        progressAnim.stop();
        root.shown = 0;
        tweenTo(root.progressTarget);
    }

    onProgressTargetChanged: tweenTo(root.progressTarget)
    onRevealActiveChanged: if (revealActive) reveal()

    Component.onCompleted: {
        if (revealActive) {
            reveal();
        } else {
            progressAnim.stop();
            root.shown = root.progressTarget;
        }
    }

    implicitWidth: 24
    implicitHeight: 24

    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: root.clicked()
    }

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
        name: "disc"
        size: 20
        anchors.centerIn: parent
        scale: 0.55
        opacity: root.hasPlayer ? 0 : 0.55

        Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
    }

    ClippingRectangle {
        anchors.centerIn: parent
        width: root.width - root.artInset * 2
        height: width
        radius: width / 2
        color: Qt.alpha(Config.foregroundColor, 0.25)
        opacity: root.hasPlayer ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }

        Image {
            anchors.fill: parent
            source: MediaService.artUrl
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(64, 64)
            opacity: status === Image.Ready ? 1 : 0

            Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: MediaService.playing ? 0 : 0.6

            Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
        }

        Row {
            anchors.centerIn: parent
            spacing: 2.5
            opacity: MediaService.playing ? 0 : 1

            Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }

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
            let label;
            if (artist === "" && title === "")
                label = MediaService.playing ? "Media playing" : "Media paused";
            else if (artist === "")
                label = title;
            else if (title === "")
                label = artist;
            else
                label = artist + " – " + title;

            return label + "\nClick to expand";
        }
    }
}
