// The app-icon Loader's component reads `root` from this file; see the same
// pragma in LauncherView.qml for why it is stated rather than left to
// creation-context lookup.
pragma ComponentBehavior: Bound

import Quickshell.Widgets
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

    // Whether this row carries a button for its second action. Read in two
    // places — the button itself, and the slot the label stops short of — so
    // the two cannot disagree about whether the space is reserved.
    readonly property bool hasSecondary: String(root.item.secondaryIcon ?? "") !== ""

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
        // The badge and the secondary button share one slot on the right, and
        // no row kind wants both. The space is reserved by `hasSecondary`
        // rather than by the button's own `visible`, so the label does not
        // re-elide when the button appears on selection — an invisible item
        // still occupies its anchors.
        anchors.right: badge.visible ? badge.left
            : root.hasSecondary ? secondary.left
            : parent.right
        anchors.leftMargin: Config.launcherRowInset
        anchors.rightMargin: Config.launcherRowGap
        anchors.verticalCenter: parent.verticalCenter
        spacing: Config.launcherRowGap

        Item {
            id: iconSlot

            width: Config.launcherIconSize
            height: Config.launcherIconSize
            anchors.verticalCenter: parent.verticalCenter

            // An app brings its own artwork; a window borrows its
            // application's, when the Hyprland class can be matched to a
            // desktop entry; an emoji *is* its own artwork; everything else
            // gets a glyph from the island's icon set.
            //
            // A Loader rather than a `visible:`-gated AppIcon, because its
            // icon binding dereferences the desktop entry and bindings
            // evaluate whether or not the item is visible — a hidden AppIcon
            // on a mode row would throw on every rebuild
            Loader {
                id: artwork

                anchors.fill: parent

                readonly property var appEntry: {
                    if (root.item.kind === "app")
                        return root.item.entry ?? null;
                    if (root.item.kind === "window")
                        return WindowsService.entryForClass(root.item.appClass ?? "");
                    return null;
                }

                active: artwork.appEntry !== null

                sourceComponent: Component {
                    AppIcon { entry: artwork.appEntry }
                }
            }

            // The emoji itself. Noto Color Emoji named explicitly: the default
            // sans family on this system reports coverage for emoji
            // codepoints and draws them as flat monochrome outlines, so
            // leaving the family unset quietly loses the colour.
            Text {
                anchors.centerIn: parent
                visible: root.item.kind === "emoji"
                text: root.item.emoji ?? ""
                font.family: "Noto Color Emoji"
                font.pixelSize: 18
            }

            // A clipboard image clip, drawn as itself. The whole point of the
            // clipboard mode is recognising what you copied, and a screenshot
            // is not recognisable from the line of metadata clipcat prints for
            // it.
            //
            // ClippingRectangle rather than a rounded Rectangle with `clip`,
            // because Qt's clip is a rectangle and would square the corners
            // straight back off — same reason the notification preview uses
            // one. The frame appears only once the image is decoded, so a file
            // clipcat has since collected does not leave a hole: the glyph
            // below stays up instead.
            //
            // Left instantiated on every row, unlike the secondary button
            // below: an Image with an empty source loads nothing and says
            // nothing, and an invisible ClippingRectangle costs no render
            // pass. It is Icon that complains about being handed no name,
            // which is why that one needs a Loader and this one does not.
            ClippingRectangle {
                id: thumbnail

                anchors.fill: parent
                radius: Config.launcherThumbnailRadius
                visible: preview.status === Image.Ready
                color: Qt.alpha(Config.foregroundColor, 0.06)

                Image {
                    id: preview

                    anchors.fill: parent
                    source: root.item.image ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    // Decoded at roughly the size it is drawn rather than the
                    // size it was copied at: these are screenshots, and eight
                    // of them at full resolution is a lot of pixmap for a slot
                    // this small. Three times over, so the crop still has
                    // pixels to spare on the short edge of a wide image.
                    sourceSize.width: Config.launcherIconSize * 3
                    sourceSize.height: Config.launcherIconSize * 3
                }
            }

            // A theme's palette, as four bands in a disc.
            //
            // The palette *is* the description — a colour scheme is a thing you
            // recognise by looking at it, which is the same argument that makes
            // the wallpaper mode a grid of pictures and the emoji mode a grid of
            // glyphs. This replaced a single filled circle carrying the theme's
            // icon: one circle can show a theme's colour but not its palette,
            // and by ten themes the glyphs had stopped meaning anything (four
            // of them were bare shapes standing in for "a grey base").
            //
            // The bands are ground, surface, line, signature — see
            // Themes.paletteFor, which derives them so a new theme previews
            // correctly without anyone drawing one.
            //
            // **Canvas, because `clip` cannot do this.** Clipping is to the
            // bounding box and not to the rounded shape, so a Row of coloured
            // rectangles inside a `radius`-ed parent comes out square at the
            // corners — the same trap the lock's menu hit from the other side.
            // An arc path as the clip region is what actually rounds it.
            Canvas {
                id: swatch

                anchors.centerIn: parent

                readonly property var bands: root.item.palette ?? []
                readonly property bool shown: swatch.bands.length > 0

                visible: swatch.shown
                width: 22
                height: 22

                // The rows are rebuilt when the list is, so this repaints on
                // content rather than on every frame. The theme's *own* colours
                // are what each band shows, so a theme transition does not move
                // them — only the hairline below follows the active theme, and
                // it is a sibling precisely so this canvas never repaints for it.
                onBandsChanged: swatch.requestPaint()

                onPaint: {
                    const ctx = swatch.getContext("2d");
                    ctx.reset();

                    const n = swatch.bands.length;
                    if (n === 0)
                        return;

                    const r = swatch.width / 2;

                    ctx.beginPath();
                    ctx.arc(r, r, r, 0, Math.PI * 2);
                    ctx.clip();

                    // Bands overlap by a pixel on purpose: at 22px across four
                    // of them the edges land on fractions, and rounding each
                    // one independently leaves hairline gaps of whatever is
                    // behind the canvas.
                    const w = swatch.width / n;
                    for (let i = 0; i < n; i++) {
                        ctx.fillStyle = String(swatch.bands[i]);
                        ctx.fillRect(Math.floor(i * w), 0,
                                     Math.ceil(w) + 1, swatch.height);
                    }
                }
            }

            // The hairline, so a band the colour of the panel still reads as a
            // disc rather than as a hole. A sibling of the canvas rather than a
            // stroke inside it: as a token it animates through a theme change
            // for free, where a stroke would mean repainting the canvas on
            // every frame of the transition.
            Rectangle {
                anchors.centerIn: parent

                visible: swatch.shown
                width: swatch.width
                height: swatch.height
                radius: width / 2

                color: "transparent"
                border.width: 1
                border.color: Config.border
            }

            // The glyph fallback, and the mode list's own icons. Covers every
            // row that names an icon and has no artwork of its own: modes,
            // shell commands, calculator readouts, and windows whose class
            // matched no desktop entry.
            //
            // Shown at the same weight whether or not the row is selected.
            //
            // `color` must be opaque and dimming must go through `opacity`:
            // Icon substitutes `color.toString()` into the SVG's `stroke`, and
            // a colour carrying alpha stringifies as #AARRGGBB, which is not
            // the byte order SVG reads — the alpha ends up in the colour
            // channels. Every other Icon in the shell passes an opaque colour
            // for this reason; measured, see the probe in the commit message.
            Icon {
                anchors.centerIn: parent
                visible: !artwork.active && !thumbnail.visible && !swatch.shown
                    && root.item.kind !== "emoji"
                    && String(root.item.icon ?? "") !== ""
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
        // Square for a single character, a pill for anything longer.
        //
        // It held exactly one character until the keybinds mode, whose rows
        // put a whole combination here — "Super+Shift+Ctrl+L" is the slot's
        // worst case. Only the width gives: the height stays fixed because
        // the launcher's paging maths is built on rows of one height, and a
        // badge that could grow taller than its row would quietly break it.
        width: Math.max(
            Config.launcherBadgeSize,
            Math.min(badgeText.implicitWidth + Config.launcherRowGap,
                     Config.launcherBadgeMaxWidth))
        height: Config.launcherBadgeSize
        radius: 6
        // Monochrome like the rest of the row — the accent belongs to the
        // indicator circle alone
        color: Qt.alpha(Config.foregroundColor, root.selected ? 0.16 : 0.09)

        Text {
            id: badgeText

            anchors.centerIn: parent
            // Bounded by the pill it sits in, so a combination longer than
            // the cap elides instead of painting out over the label. It
            // should not come up — the cap is wider than anything the config
            // can currently bind — and losing the end of a key combination is
            // bad enough to be worth saying that out loud.
            width: Math.min(implicitWidth, Config.launcherBadgeMaxWidth
                - Config.launcherRowGap)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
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
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // Pointing at a row selects it, so the pointer and the keyboard share
        // one selection instead of each having their own — Enter after a hover
        // activates what is under the cursor, which is what it looks like it
        // will do.
        //
        // Movement only: `onEntered` is deliberately not handled. Rows are
        // created under a cursor that is already sitting wherever the island
        // drew, and Qt sends them a synthetic enter — so handling it meant
        // opening the launcher with the mouse at rest over the island silently
        // selected whichever row landed under the pointer. Measured: a fresh
        // open reported selected=17 of 24 rows, which is an arbitrary thing
        // for Enter to have been aimed at.
        onPositionChanged: LauncherService.select(root.rowIndex)

        // Right click takes the row's second action, mirroring Shift+Enter —
        // running a shell command in a terminal, dropping a clipboard clip
        onClicked: mouse => {
            IslandService.interact();

            if (mouse !== null && mouse.button === Qt.RightButton)
                LauncherService.activateSecondary(root.rowIndex);
            else
                LauncherService.activate(root.rowIndex);
        }
    }

    // The row's own button for its second action, on the rows that name one:
    // copying an emoji rather than typing it, dropping a clipboard clip.
    // Declared after the row's MouseArea so it is the one that gets the click
    // — later siblings are on top.
    //
    // Shown on the *selected* row rather than the hovered one. The button
    // tracks hover itself, and a MouseArea's hover is single-winner, so a
    // hover-gated button would take the hover that was keeping it visible the
    // moment the cursor reached it, and flicker. Pointing at a row selects it
    // anyway, so this is the same affordance without that — and it also hands
    // the keyboard's selected row the button that Shift+Enter presses.
    //
    // It sits in the badge's slot, which the rows that have one leave empty.
    //
    // A Loader rather than a `visible:`-gated IconButton, and `active` rather
    // than `visible` is what gates it: Icon resolves its path whether or not
    // it is visible, so a button sitting unused on every app and mode row
    // asked the icon set for ".svg" and logged the failed read on every
    // rebuild — forty-three of them for one pass through the modes. The
    // Loader keeps its own width while empty, which is what lets the label
    // above still stop short of the slot.
    Loader {
        id: secondary

        anchors.right: parent.right
        anchors.rightMargin: Config.launcherRowInset
        anchors.verticalCenter: parent.verticalCenter

        width: Config.launcherBadgeSize
        height: Config.launcherBadgeSize

        active: root.hasSecondary
        visible: root.hasSecondary && root.selected

        sourceComponent: Component {
            IconButton {
                anchors.fill: parent

                icon: String(root.item.secondaryIcon ?? "")
                iconSize: 13
                buttonColor: Qt.alpha(Config.foregroundColor, 0.16)
                // The one place a launcher row is not monochrome, and only for
                // the buttons that throw something away: a destructive button
                // should not look like the one beside it that merely copies.
                hoverColor: root.item.secondaryDestroys === true
                    ? Qt.alpha(Config.dangerColor, 0.45)
                    : Qt.alpha(Config.foregroundColor, 0.3)

                onClicked: {
                    IslandService.interact();
                    LauncherService.activateSecondary(root.rowIndex);
                }
            }
        }
    }
}
