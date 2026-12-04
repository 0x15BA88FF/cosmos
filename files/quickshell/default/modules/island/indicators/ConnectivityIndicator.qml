import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24

    readonly property color fgl: Qt.lighter(Config.foregroundColor, 0.2)
    readonly property color green: Config.greenColor
    readonly property color blue: Config.blueColor

    readonly property bool airplane: !NetworkService.wifiEnabled
        && !NetworkService.wiredConnected
        && !BluetoothService.enabled
    readonly property bool wifiConnected: NetworkService.wifiEnabled
        && NetworkService.wifiConnected
    readonly property real strength: NetworkService.activeNetwork
        ? NetworkService.activeNetwork.signalStrength : 0

    readonly property bool wiredConnected: NetworkService.wiredConnected
    readonly property bool wiredLink: NetworkService.wiredLink
    readonly property var wiredDevice: NetworkService.activeWiredDevice

    // Android USB tethering presents itself as a wired interface whose name
    // contains "usb" (usb0) or "rndis"; docks/adapters usually look like
    // regular ethernet devices.
    readonly property bool usbTether: {
        const device = root.wiredDevice;
        return device !== null && /usb|rndis/i.test(device.name ?? "");
    }

    property bool revealActive: false
    property real animatedStrength: 0
    property real revealAmount: 1

    // Wi-Fi strength and the wired/airplane ring fill in from empty when the
    // island opens instead of snapping to the current state.
    NumberAnimation {
        id: strengthAnim
        target: root
        property: "animatedStrength"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    NumberAnimation {
        id: revealAnim
        target: root
        property: "revealAmount"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    function tweenStrength(value) {
        strengthAnim.stop();
        strengthAnim.from = root.animatedStrength;
        strengthAnim.to = Math.max(0, Math.min(1, value));
        strengthAnim.start();
    }

    function reveal() {
        strengthAnim.stop();
        revealAnim.stop();
        root.animatedStrength = 0;
        root.revealAmount = 0;
        revealAnim.from = 0;
        revealAnim.to = 1;
        revealAnim.start();
        tweenStrength(root.strength);
    }

    onStrengthChanged: tweenStrength(root.strength)
    onRevealActiveChanged: if (revealActive) reveal()

    Component.onCompleted: {
        if (revealActive) {
            reveal();
        } else {
            strengthAnim.stop();
            revealAnim.stop();
            root.animatedStrength = root.strength;
            root.revealAmount = 1;
        }
    }

    readonly property int litSegments: root.wifiConnected
        ? Math.max(root.revealAmount >= 1 ? 1 : 0,
            Math.min(8, Math.ceil(root.animatedStrength * 8)))
        : 0

    readonly property bool btOn: BluetoothService.enabled
    readonly property int btDevices: BluetoothService.connectedDevices.length
    readonly property string btText: root.btDevices > 9 ? "9+" : String(root.btDevices)
    readonly property bool btSearching: BluetoothService.searching

    // Bluetooth dot tuning knobs.
    readonly property color btSearchColor: Qt.lighter(root.blue, 1.25)
    readonly property real btRadiusMin: 6
    readonly property real btRadiusMax: 8

    property real btPulse: 0

    onAirplaneChanged: canvas.requestPaint()
    onLitSegmentsChanged: canvas.requestPaint()
    onRevealAmountChanged: canvas.requestPaint()
    onWiredConnectedChanged: canvas.requestPaint()
    onBtOnChanged: canvas.requestPaint()
    onBtSearchingChanged: canvas.requestPaint()
    onBtPulseChanged: canvas.requestPaint()

    function tooltipText(): string {
        if (root.airplane)
            return "Airplane mode";

        const parts = [];

        if (root.wiredConnected) {
            const device = root.wiredDevice;
            const kind = root.usbTether ? "USB tethering" : "Ethernet";
            const speed = device !== null && device.linkSpeed > 0
                ? " (%1Mb/s)".arg(device.linkSpeed) : "";
            parts.push(kind + " connected" + speed);
        } else if (root.wiredLink) {
            parts.push("Wired link detected");
        }

        if (root.wifiConnected) {
            const name = NetworkService.activeNetwork
                ? NetworkService.activeNetwork.name : "";
            const strength = Math.round(root.strength * 100);
            parts.push(name === ""
                ? "Wi-Fi connected (%1%)".arg(strength)
                : "Wi-Fi: %1 (%2%)".arg(name).arg(strength));
        } else if (NetworkService.wifiEnabled) {
            parts.push("Wi-Fi on, not connected");
        } else {
            parts.push("Wi-Fi off");
        }

        if (root.btSearching)
            parts.push("Bluetooth searching");
        else if (root.btOn)
            parts.push(root.btDevices > 0
                ? "Bluetooth: %1 connected".arg(root.btDevices)
                : "Bluetooth on");
        else
            parts.push("Bluetooth off");

        return parts.join(" · ");
    }

    SequentialAnimation on btPulse {
        running: root.btSearching
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { from: 1; to: 0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }

    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Canvas {
        id: canvas
        anchors.fill: parent

        readonly property real cx: 12
        readonly property real cy: 12
        readonly property real startAngle: -Math.PI / 2

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.lineCap = "butt";

            ctx.lineWidth = 2.5;
            if (root.airplane) {
                ctx.globalAlpha = root.revealAmount;
                ctx.strokeStyle = root.fgl;
                ctx.beginPath();
                ctx.arc(canvas.cx, canvas.cy, 10.6, 0, Math.PI * 2);
                ctx.stroke();
                ctx.globalAlpha = 1;
            } else {
                const segs = 8;
                const segAngle = Math.PI * 2 / segs;
                const gap = segAngle * 0.25;

                // Wired connection = full blue ring; Wi-Fi = green segments.
                const lit = root.wiredConnected
                    ? Math.ceil(segs * root.revealAmount)
                    : (root.wifiConnected ? root.litSegments : 0);
                const litColor = root.wiredConnected ? root.blue : root.green;

                for (let i = 0; i < segs; i++) {
                    const from = canvas.startAngle + i * segAngle + gap / 2;
                    ctx.strokeStyle = i < lit ? litColor : root.fgl;
                    ctx.beginPath();
                    ctx.arc(canvas.cx, canvas.cy, 10.6, from, from + segAngle - gap);
                    ctx.stroke();
                }
            }

            const pulse = root.btSearching ? root.btPulse : 0;
            const btRadius = root.btRadiusMin
                + pulse * (root.btRadiusMax - root.btRadiusMin);

            ctx.fillStyle = root.btOn
                ? (root.btSearching ? root.btSearchColor : root.blue)
                : root.fgl;
            ctx.beginPath();
            ctx.arc(canvas.cx, canvas.cy, btRadius, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    Text {
        visible: root.btOn
        anchors.centerIn: parent
        width: 10
        height: 10
        text: root.btText
        color: Config.foregroundColor
        font.pixelSize: 9
        minimumPixelSize: 4
        fontSizeMode: Text.Fit
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Tooltip {
        text: root.tooltipText()
    }
}
