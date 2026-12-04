import QtQuick
import Quickshell.Widgets

import "../../common"
import "../../../config"
import "../../../services"

// Expanded media card: a spinning artwork disc with a combined Cava and
// playback-progress ring. The island owns the rounded background around it.
Item {
    id: root

    // Fixed card width keeps the island stable while titles change; the
    // details column elides into the reserved space before the controls.
    readonly property int cardWidth: 400
    implicitWidth: cardWidth
    readonly property int verticalPad: 4
    implicitHeight: Math.max(ringSize, mainControlSize, textColumn.implicitHeight)
        + verticalPad * 2

    readonly property int leftPad: 4
    readonly property int rightPad: 12
    readonly property int gap: 10
    readonly property int controlSize: 32
    readonly property int mainControlSize: 40
    readonly property int controlGap: 8

    readonly property int ringSize: 58
    readonly property int discSize: 38
    readonly property int ringInnerRadius: 22
    readonly property int ringBars: 56
    readonly property real barWidth: 2.2
    readonly property real barMin: 2
    readonly property real barMax: 9
    readonly property int holeSize: 8
    readonly property int spinDuration: Config.durationAmbient

    readonly property color playedColor: "#30d158"
    readonly property color remainingColor: Qt.alpha(Config.foregroundColor, 0.22)
    readonly property int titleSize: 12
    readonly property int artistSize: 13
    readonly property int skipIconSize: 17
    readonly property int playIconSize: 21

    readonly property string title: MediaService.trackTitle !== ""
        ? MediaService.trackTitle : "Nothing playing"
    readonly property string artist: MediaService.trackArtist

    function levelAt(i) {
        const values = CavaService.values;
        const count = values ? values.length : 0;
        if (count === 0)
            return 0;
        const half = root.ringBars / 2;
        const j = Math.min(i, root.ringBars - i);
        const p = j / half * (count - 1);
        const a = Math.floor(p);
        const b = Math.min(count - 1, a + 1);
        const raw = values[a] + (values[b] - values[a]) * (p - a);
        // Apply a gentle expansion so quieter passages remain visible while
        // peaks reach farther out into the ring.
        return Math.max(0, Math.min(1, Math.pow(Math.max(0, raw), 0.8) * 1.1));
    }

    component MediaButton: Item {
        id: button

        property string icon: ""
        property int iconSize: 17
        property int size: 32
        property bool filled: false
        // Marks the transport's primary action (play/pause); the island
        // keyboard ring opens its selection here when the card is expanded
        property bool primary: false
        property color iconColor: Config.foregroundColor
        signal clicked()

        implicitWidth: size
        implicitHeight: size
        // Row positions children using their implicit size, but the item
        // itself still needs real dimensions for its background and hit area.
        width: size
        height: size
        opacity: enabled ? 1 : 0.3
        Behavior on opacity { NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: {
                if (buttonArea.containsMouse && button.enabled)
                    return Qt.alpha(Config.foregroundColor, buttonArea.pressed ? 0.20 : 0.12);
                return button.filled ? Qt.alpha(Config.foregroundColor, 0.14) : "transparent";
            }
            Behavior on color { ColorAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }
        }

        Icon {
            name: button.icon
            size: button.iconSize
            anchors.centerIn: parent
            color: button.iconColor
        }

        MouseArea {
            id: buttonArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    Item {
        id: ring

        property bool keyboardSkip: true
        property real shown: 0
        property real barReveal: 1

        readonly property real targetShown: scrub.dragging ? scrub.dragValue : MediaService.progress

        // Progress and the Cava bar lengths ease toward their live values.
        // Opening the card replays both from empty instead of snapping.
        NumberAnimation {
            id: shownAnim
            target: ring
            property: "shown"
            duration: Config.durationReveal
            easing.type: Config.easingStandard
        }

        NumberAnimation {
            id: barRevealAnim
            target: ring
            property: "barReveal"
            duration: Config.durationReveal
            easing.type: Config.easingStandard
        }

        function tweenShown(value) {
            shownAnim.stop();
            shownAnim.from = ring.shown;
            shownAnim.to = Math.max(0, Math.min(1, value));
            shownAnim.start();
        }

        function animateFromZero() {
            shownAnim.stop();
            ring.shown = 0;
            barRevealAnim.stop();
            ring.barReveal = 0;
            barRevealAnim.from = 0;
            barRevealAnim.to = 1;
            barRevealAnim.start();
            tweenShown(ring.targetShown);
        }

        onTargetShownChanged: {
            if (scrub.dragging) {
                shownAnim.stop();
                ring.shown = scrub.dragValue;
            } else {
                tweenShown(ring.targetShown);
            }
        }

        Connections {
            target: IslandService
            function onMediaExpandedChanged() {
                if (IslandService.mediaExpanded)
                    ring.animateFromZero();
            }
        }

        Component.onCompleted: {
            if (IslandService.mediaExpanded) {
                animateFromZero();
            } else {
                shownAnim.stop();
                ring.shown = ring.targetShown;
            }
        }

        x: root.leftPad
        anchors.verticalCenter: parent.verticalCenter
        width: root.ringSize
        height: root.ringSize

        Repeater {
            model: root.ringBars

            Item {
                id: bar

                readonly property real level: root.levelAt(index)
                readonly property bool played: !MediaService.hasProgress
                    || (index + 0.5) / root.ringBars <= ring.shown

                x: ring.width / 2
                y: ring.height / 2
                width: 0
                height: 0
                rotation: (index + 0.5) / root.ringBars * 360 - 90

                Rectangle {
                    x: root.ringInnerRadius
                    y: -root.barWidth / 2
                    width: (root.barMin + bar.level * (root.barMax - root.barMin)) * ring.barReveal
                    height: root.barWidth
                    radius: height / 2
                    color: bar.played
                        ? Qt.alpha(root.playedColor, MediaService.playing ? 1 : 0.55)
                        : root.remainingColor
                    Behavior on width { NumberAnimation { duration: Config.durationReactive; easing.type: Config.easingStandard } }
                    Behavior on color { ColorAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }
                }
            }
        }

        Item {
            id: disc

            anchors.centerIn: parent
            width: root.discSize
            height: root.discSize

            ClippingRectangle {
                anchors.fill: parent
                radius: root.discSize / 2
                color: "transparent"

                Item {
                    id: artSource

                    anchors.fill: parent

                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: root.spinDuration
                        loops: Animation.Infinite
                        running: true
                        paused: !MediaService.playing
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: root.discSize / 2
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.alpha(Config.foregroundColor, 0.22) }
                            GradientStop { position: 1; color: Qt.alpha(Config.foregroundColor, 0.06) }
                        }
                    }

                    Icon {
                        name: "disc"
                        size: 22
                        anchors.centerIn: parent
                        color: Qt.alpha(Config.foregroundColor, 0.7)
                        opacity: artImage.status === Image.Ready ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
                    }

                    Image {
                        id: artImage
                        anchors.fill: parent
                        source: MediaService.artUrl
                        asynchronous: true
                        cache: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(root.discSize * 2, root.discSize * 2)
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }
                    }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: root.holeSize
                height: root.holeSize
                radius: width / 2
                color: "black"
            }
        }

        MouseArea {
            id: scrub

            property bool dragging: false
            property real dragValue: 0
            anchors.fill: parent
            enabled: MediaService.canSeek && MediaService.hasProgress
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

            function fractionAt(x, y) {
                let a = Math.atan2(x - width / 2, -(y - height / 2));
                if (a < 0)
                    a += 2 * Math.PI;
                return a / (2 * Math.PI);
            }

            onPressed: mouse => {
                if (Math.hypot(mouse.x - width / 2, mouse.y - height / 2) < root.discSize / 2) {
                    mouse.accepted = false;
                    return;
                }
                dragging = true;
                dragValue = fractionAt(mouse.x, mouse.y);
            }
            onPositionChanged: mouse => {
                if (dragging)
                    dragValue = fractionAt(mouse.x, mouse.y);
            }
            onReleased: {
                if (!dragging)
                    return;
                MediaService.seekTo(dragValue);
                dragging = false;
            }
            onCanceled: dragging = false
        }
    }

    Column {
        id: textColumn

        anchors.left: ring.right
        anchors.leftMargin: root.gap
        anchors.right: controls.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            id: titleText
            width: parent.width
            text: root.title
            color: Config.foregroundColor
            font.pixelSize: root.titleSize
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
        }

        Text {
            id: artistText
            width: parent.width
            text: root.artist
            visible: root.artist !== ""
            color: Qt.alpha(Config.foregroundColor, 0.55)
            font.pixelSize: root.artistSize
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
        }
    }

    Row {
        id: controls

        anchors.right: parent.right
        anchors.rightMargin: root.rightPad
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.controlGap
        // Keep the group as a single, predictable centered row even though
        // the play button is larger than the skip buttons.
        height: root.mainControlSize

        MediaButton {
            size: root.controlSize
            y: (root.mainControlSize - size) / 2
            icon: "skip-back"
            iconSize: root.skipIconSize
            enabled: MediaService.canGoPrevious
            onClicked: MediaService.previous()
            Tooltip { text: "Previous" }
        }

        MediaButton {
            size: root.mainControlSize
            y: 0
            filled: true
            primary: true
            icon: MediaService.playing ? "pause" : "play"
            iconSize: root.playIconSize
            enabled: MediaService.canToggle
            onClicked: MediaService.togglePlaying()
            Tooltip { text: MediaService.playing ? "Pause" : "Play" }
        }

        MediaButton {
            size: root.controlSize
            y: (root.mainControlSize - size) / 2
            icon: "skip-forward"
            iconSize: root.skipIconSize
            enabled: MediaService.canGoNext
            onClicked: MediaService.next()
            Tooltip { text: "Next" }
        }
    }
}
