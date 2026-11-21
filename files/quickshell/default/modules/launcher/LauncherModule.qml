import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls

import "../common"
import "../../config"

PanelWindow {
    id: launcher

    property bool shown: false
    property int selectedIndex: 0

    readonly property int boxWidth: 560
    readonly property int padding: 10
    readonly property int entryHeight: 40
    readonly property int maxListHeight: 400

    readonly property var results: {
        const query = input.text.toLowerCase();
        return DesktopEntries.applications.values.filter(entry =>
            entry.name.toLowerCase().includes(query)
                || entry.id.toLowerCase().includes(query)
        );
    }

    visible: shown
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "cosmos-launcher"

    onShownChanged: {
        if (shown) {
            input.text = "";
            selectedIndex = 0;
            input.forceActiveFocus();
        }
    }

    function open(): void { shown = true; }
    function close(): void { shown = false; }
    function toggle(): void { shown = !shown; }

    function moveSelection(delta): void {
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + delta));
    }

    function launch(index) {
        const entry = results[index ?? selectedIndex];
        if (!entry)
            return;

        shown = false;
        entry.execute();
    }

    IpcHandler {
        target: "launcher"

        function open(): void { launcher.open(); }
        function close(): void { launcher.close(); }
        function toggle(): void { launcher.toggle(); }
    }

    // Dimmed backdrop; clicking it dismisses the launcher
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)

        MouseArea {
            anchors.fill: parent
            onClicked: launcher.close()
        }
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: launcher.boxWidth
        height: column.height + launcher.padding * 2
        radius: Config.cornerRadius
        color: Config.backgroundColor

        Column {
            id: column

            x: launcher.padding
            y: launcher.padding
            width: parent.width - launcher.padding * 2
            spacing: launcher.padding

            TextField {
                id: input

                width: parent.width
                focus: launcher.shown
                font.pixelSize: 15
                color: Config.foregroundColor
                placeholderText: "Search…"
                placeholderTextColor: Qt.rgba(1, 1, 1, 0.4)
                selectByMouse: true

                background: Rectangle { color: "transparent" }

                onTextChanged: launcher.selectedIndex = 0

                Keys.onEscapePressed: launcher.close()
                Keys.onReturnPressed: launcher.launch()
                Keys.onEnterPressed: launcher.launch()
                Keys.onUpPressed: launcher.moveSelection(-1)
                Keys.onDownPressed: launcher.moveSelection(1)
            }

            ListView {
                id: list

                width: parent.width
                height: Math.min(contentHeight, launcher.maxListHeight)
                clip: true
                model: launcher.results
                currentIndex: launcher.selectedIndex

                delegate: Rectangle {
                    width: list.width
                    height: launcher.entryHeight
                    radius: 10
                    color: index === launcher.selectedIndex ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Item {
                            width: 22
                            height: 22

                            AppIcon {
                                entry: modelData
                                anchors.fill: parent
                            }
                        }

                        Text {
                            text: modelData.name
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: 14
                            color: Config.foregroundColor
                            elide: Text.ElideRight
                            width: parent.width - 22 - parent.spacing
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: launcher.selectedIndex = index
                        onClicked: launcher.launch(index)
                    }
                }
            }
        }
    }
}
