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

    height: Config.launcherRowHeight
    radius: Config.launcherRowRadius

    // Monochrome, deliberately. The mode's accent is worn by the indicator
    // circle beside the input and by nothing else: a tinted selection bed made
    // the whole list change colour per mode, which read as a theme switch
    // rather than as a mode. Selection is brightness, hover is a fainter step
    // of the same, so pointing at a row never looks like selecting it.
    color: root.selected ? Qt.alpha(Config.foregroundColor, 0.14)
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
            // island's icon set.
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

            // Every mode row shows its icon, at the same weight, whether or not
            // it is the selected one.
            //
            // `color` must be opaque and dimming must go through `opacity`:
            // Icon substitutes `color.toString()` into the SVG's `stroke`, and
            // a colour carrying alpha stringifies as #AARRGGBB, which is not
            // the byte order SVG reads — the alpha ends up in the colour
            // channels. Every other Icon in the shell passes an opaque colour
            // for this reason; measured, see the probe in the commit message.
            Icon {
                anchors.centerIn: parent
                visible: root.item.kind === "mode"
                name: root.item.icon ?? ""
                size: 18
                color: Config.foregroundColor
                opacity: root.selected ? 1 : 0.8

                Behavior on opacity {
                    NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                }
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
        // Monochrome like the rest of the row — the accent belongs to the
        // indicator circle alone
        color: Qt.alpha(Config.foregroundColor, root.selected ? 0.16 : 0.09)

        Text {
            anchors.centerIn: parent
            text: String(root.item.badge ?? "")
            font.pixelSize: 11
            font.bold: true
            font.family: "monospace"
            color: Config.foregroundColor
            opacity: root.selected ? 1 : 0.7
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
