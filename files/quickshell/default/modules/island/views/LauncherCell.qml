pragma ComponentBehavior: Bound

import Quickshell.Widgets
import QtQuick

import "../../../config"
import "../../../services"

// One cell of a grid mode: LauncherRow's counterpart for the modes that are
// not lists.
//
// No label, no sublabel, no icon slot — the content is all three at once,
// which is the whole reason those modes get a grid. Two kinds of content, and
// the result object says which by carrying an `emoji` or an `image`: a glyph
// for the emoji mode, a thumbnail for the wallpaper mode. One cell rather than
// two components because everything else about them is identical — the same
// monochrome brightness steps for selection and hover, and the same rule that
// pointing at something selects it so the pointer and the keyboard share one
// selection.
Rectangle {
    id: root

    // A result object from LauncherService.results
    required property var item

    // This cell's index in the *whole* result list, not in the visible window
    // — the selection is an index into the former. Named as LauncherRow names
    // it, for the same reason: `index` belongs to the Repeater.
    required property int rowIndex

    readonly property bool selected: LauncherService.selectedIndex === root.rowIndex

    // A tile draws a picture to its own edges, so its selection cannot be a
    // tinted bed behind it the way a glyph's is — it would be invisible. It
    // gets a ring instead, drawn over the picture below.
    readonly property bool tile: String(root.item.image ?? "") !== ""

    radius: root.tile ? Config.launcherWallpaperRadius : Config.launcherEmojiRadius

    color: root.tile ? "transparent"
         : root.selected ? Qt.alpha(Config.foregroundColor, 0.14)
         : area.containsMouse ? Qt.alpha(Config.foregroundColor, 0.07)
         : "transparent"

    Behavior on color {
        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    // Noto Color Emoji named explicitly: the default sans family on this
    // system reports coverage for emoji codepoints and draws them as flat
    // monochrome outlines, so leaving the family unset quietly loses the
    // colour. Same measurement as the row's emoji slot.
    Text {
        anchors.centerIn: parent

        visible: !root.tile
        text: root.item.emoji ?? ""
        font.family: "Noto Color Emoji"
        font.pixelSize: Config.launcherEmojiSize
    }

    // The picture. ClippingRectangle rather than a rounded Rectangle with
    // `clip`, because Qt's clip is a rectangle and would square the corners
    // straight back off — the same reason the notification preview and the
    // clipboard thumbnail use one.
    ClippingRectangle {
        anchors.fill: parent
        anchors.margins: Config.launcherTileGap / 2

        visible: root.tile
        radius: root.radius
        color: Qt.alpha(Config.foregroundColor, 0.06)

        Image {
            anchors.fill: parent

            source: root.tile ? root.item.image : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Decoded near the size it is drawn, not at the size it was shot:
            // these are 5-to-17MB photographs and nine of them at full
            // resolution is hundreds of megabytes of pixmap for a strip of
            // thumbnails. Twice over, for a crisp edge on a scaled display.
            sourceSize.width: root.width * 2
        }
    }

    // Where the keyboard is, as an outline.
    //
    // A tile draws a picture to its own edges, so it cannot show selection the
    // way a glyph cell does — a translucent bed over a photograph is nearly
    // invisible, and tinting the picture itself changes the thing you are
    // trying to judge. An outline sits on top of any image and reads as focus
    // rather than as a property of the wallpaper.
    //
    // This is the only ring. The wallpaper in use had one too for a while, and
    // the two were indistinguishable: one outline on a grid of pictures can
    // only mean one thing, so it means focus, and the mode simply opens with
    // focus on the wallpaper that is up.
    Rectangle {
        anchors.fill: parent
        anchors.margins: Config.launcherTileGap / 2

        visible: root.tile && (root.selected || area.containsMouse)
        radius: root.radius
        color: "transparent"
        border.width: 2
        border.color: root.selected
            ? Config.foregroundColor
            : Qt.alpha(Config.foregroundColor, 0.4)

        Behavior on border.color {
            ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // Movement only. `onEntered` is deliberately unhandled, for the reason
        // LauncherRow spells out: cells are created under a cursor that is
        // already somewhere, and Qt sends them a synthetic enter — handling it
        // would select whichever cell happened to land under the pointer on
        // open.
        onPositionChanged: LauncherService.select(root.rowIndex)

        // A cell is too small for the button a row would carry, so a second
        // action here is right click and Shift+Enter only — which in the emoji
        // mode is copy instead of type, and in the wallpaper mode is nothing.
        onClicked: mouse => {
            IslandService.interact();

            if (mouse !== null && mouse.button === Qt.RightButton)
                LauncherService.activateSecondary(root.rowIndex);
            else
                LauncherService.activate(root.rowIndex);
        }
    }
}
