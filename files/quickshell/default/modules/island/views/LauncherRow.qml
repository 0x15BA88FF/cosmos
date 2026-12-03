// The app-icon Loader's component reads `root` from this file; see the same
// pragma in LauncherView.qml for why it is stated rather than left to
// creation-context lookup.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One launcher row. The same delegate renders a mode on the base view and an
// app in Apps mode — they differ only in which artwork goes in the icon slot
// and what activating them does, both of which the result object carries. One
// row shape means the list does not visibly change character when you enter a
// mode; it is the same list, filtered differently.
//
// The row's layout constants live in Config rather than here because
// LauncherView measures rows to size the island, and it has to measure against
// the same numbers this lays out with.
Rectangle {
    id: root

    // A result object from LauncherService.results
    required property var item

    // This row's index in the *whole* result list, not in the visible window.
    // The selection is an index into the former, and the window scrolls over
    // it. Deliberately not called `index`: that name belongs to the Repeater.
    required property int rowIndex

    readonly property bool selected: LauncherService.selectedIndex === root.rowIndex
    readonly property color accent: root.item.accent ?? Config.blueColor

    height: Config.launcherRowHeight
    radius: Config.launcherRowRadius

    // The selection is the accent's job: a tinted bed in the mode's own colour
    // so which mode you are in is legible from the row you are on, not only
    // from the badge above. Hover is a fainter monochrome tint, so pointing at
    // a row never looks like selecting it.
    color: root.selected ? Qt.alpha(root.accent, 0.18)
         : area.containsMouse ? Qt.alpha(Config.foregroundColor, 0.07)
         : "transparent"

    Behavior on color {
        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    Row {
        id: content

        anchors.left: parent.left
        anchors.right: badge.visible ? badge.left : parent.right
        anchors.leftMargin: Config.launcherRowInset
        anchors.rightMargin: Config.launcherRowGap
        anchors.verticalCenter: parent.verticalCenter
        spacing: Config.launcherRowGap

        Item {
            id: iconSlot

            width: Config.launcherIconSize
            height: Config.launcherIconSize
            anchors.verticalCenter: parent.verticalCenter

            // An app brings its own artwork; a mode brings a glyph from the
            // island's icon set, tinted with its accent so the row reads as
            // that mode even before the label is read.
            //
            // A Loader rather than a `visible:`-gated AppIcon, because its
            // icon binding dereferences the desktop entry and bindings
            // evaluate whether or not the item is visible — a hidden AppIcon
            // on a mode row would throw on every rebuild
            Loader {
                anchors.fill: parent
                active: root.item.kind === "app"

                sourceComponent: Component {
                    AppIcon { entry: root.item.entry }
                }
            }

            Icon {
                anchors.centerIn: parent
                visible: root.item.kind === "mode"
                name: root.item.icon ?? ""
                size: 18
                color: root.selected
                    ? root.accent : Qt.alpha(Config.foregroundColor, 0.75)
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: content.width - iconSlot.width - content.spacing
            spacing: 1

            Text {
                width: parent.width
                text: root.item.label ?? ""
                font.pixelSize: 13
                color: Config.foregroundColor
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: text !== ""
                text: root.item.sublabel ?? ""
                font.pixelSize: 10
                color: Qt.alpha(Config.foregroundColor, 0.45)
                elide: Text.ElideRight
            }
        }
    }

    // The mode's prefix, on the mode's own row in the base view. The base view
    // is where the prefixes are learned, so it teaches them in passing rather
    // than needing to be documented somewhere the user will not look.
    Rectangle {
        id: badge

        anchors.right: parent.right
        anchors.rightMargin: Config.launcherRowInset
        anchors.verticalCenter: parent.verticalCenter

        visible: String(root.item.badge ?? "") !== ""
        width: Config.launcherBadgeSize
        height: Config.launcherBadgeSize
        radius: 6
        color: Qt.alpha(root.accent, root.selected ? 0.28 : 0.14)

        Text {
            anchors.centerIn: parent
            text: String(root.item.badge ?? "")
            font.pixelSize: 11
            font.bold: true
            font.family: "monospace"
            color: root.selected
                ? Config.foregroundColor : Qt.alpha(Config.foregroundColor, 0.7)
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        // Pointing at a row selects it, so the pointer and the keyboard share
        // one selection instead of each having their own — Enter after a hover
        // activates what is under the cursor, which is what it looks like it
        // will do
        onEntered: LauncherService.select(root.rowIndex)
        onPositionChanged: LauncherService.select(root.rowIndex)

        onClicked: {
            IslandService.interact();
            LauncherService.activate(root.rowIndex);
        }
    }
}
