// The row delegate below reads ids from this file — `root`, `list`. Bound
// makes those captures explicit and checkable instead of resolved through the
// creation context at runtime, which is the mechanism behind the standing
// delegate warnings in the notification views (DI-021). Same reasoning, and
// the same requirement (`required property` on every model property), as
// LauncherView.
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// A system tray item's own menu, as a surface inside the island.
//
// An overlay view, not a cycle view: it is entered by clicking an icon in the
// applications view's tray row and left through the island's back gesture, the
// same shape the launcher has. There is no popup window — a StatusNotifierItem
// menu is a DBusMenu, i.e. a *model*, and Quickshell hands it over as one
// (`QsMenuOpener.children`), so rendering it here costs nothing but a list and
// keeps the menu inside the surface that already owns the keyboard and the
// pointer. A second window would have to win focus away from the island and
// hand it back.
//
// Which item is open and how deep into its submenus we are both live in
// IslandService (trayMenuItem, trayMenuPath), because that is where the back
// stack is; this renders them and turns clicks into calls on the entries.
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.trayMenuPadding
    readonly property real verticalPadding: Config.trayMenuPadding

    readonly property var item: IslandService.trayMenuItem
    readonly property var path: IslandService.trayMenuPath

    // ---- the menu model -------------------------------------------------
    //
    // Two openers, not one. An opener holds its menu *open* for as long as it
    // points at it, which is what makes a tray application populate it
    // (DBusMenu's AboutToShow) and keep it up to date. The root one therefore
    // stays on the item's own menu for the whole time this surface is up,
    // while the second one follows the submenu being shown — so walking into a
    // submenu never closes the menu its handle came from underneath us.
    //
    // A third level closes the first submenu while its grandchild is showing.
    // Tray menus that deep are rare enough that two openers are the right
    // trade for not maintaining a dynamic chain of them; the handles stay
    // valid either way, since they belong to the item's menu tree rather than
    // to the opener.
    QsMenuOpener {
        id: rootOpener

        menu: root.item !== null ? root.item.menu : null
    }

    QsMenuOpener {
        id: subOpener

        menu: root.path.length > 0 ? root.path[root.path.length - 1] : null
    }

    readonly property var opener: root.path.length > 0 ? subOpener : rootOpener

    readonly property var published: root.opener.children !== null
        ? root.opener.children.values : []

    // Applications publish separators generously — measured: blueman's menu
    // has two in a row and one at the end, which is two of the nine visible
    // rows spent on dividers that divide nothing. Adjacent, leading and
    // trailing separators are dropped, which is also what a native menu does
    // with them.
    readonly property var entries: {
        const raw = root.published;
        const out = [];

        for (let i = 0; i < raw.length; i++) {
            const entry = raw[i];

            if (entry.isSeparator
                && (out.length === 0 || out[out.length - 1].isSeparator))
                continue;

            out.push(entry);
        }

        if (out.length > 0 && out[out.length - 1].isSeparator)
            out.pop();

        return out;
    }

    // ---- the visible window ---------------------------------------------
    //
    // Long menus scroll rather than growing the island past
    // Config.trayMenuMaxRows, on the same reasoning as the launcher's row cap:
    // the island is a pill, and a menu you have to read as a panel has stopped
    // being one. The window is a slice rather than a Flickable so that only
    // the rows on screen exist as items — which is also what keeps the
    // keyboard ring walking exactly what the user can see.
    property int windowStart: 0

    readonly property int maxStart:
        Math.max(0, root.entries.length - Config.trayMenuMaxRows)

    readonly property var rows:
        root.entries.slice(root.windowStart, root.windowStart + Config.trayMenuMaxRows)

    // Entering or leaving a submenu is a new list; start at its top
    onPathChanged: {
        root.windowStart = 0;
        root.armSettle();
    }

    // A different item's menu is a new list too
    onItemChanged: {
        root.windowStart = 0;
        root.armSettle();
    }

    // A menu that rebuilds itself shorter while it is open (applications do
    // this — a "Pause" entry becoming "Resume", a device list emptying) must
    // not leave the window parked past the end of it
    onEntriesChanged: {
        if (root.windowStart > root.maxStart)
            root.windowStart = root.maxStart;
    }

    function scrollBy(delta) {
        const next = Math.max(0, Math.min(root.maxStart, root.windowStart + delta));
        if (next === root.windowStart)
            return;

        root.windowStart = next;
    }

    // ---- size -----------------------------------------------------------

    function entryHeight(entry) {
        return entry !== null && entry.isSeparator
            ? Config.trayMenuSeparatorHeight : Config.trayMenuRowHeight;
    }

    readonly property real listHeight: {
        const rows = root.rows;
        if (rows.length === 0)
            return Config.trayMenuRowHeight;

        let total = 0;
        for (let i = 0; i < rows.length; i++)
            total += root.entryHeight(rows[i]);

        return total + (rows.length - 1) * Config.trayMenuRowSpacing;
    }

    // Whether any visible row owns a submenu, i.e. whether the trailing
    // chevron slot is in use. Reserved for the whole list or for none of it, so
    // the text column does not change width row by row
    readonly property bool anySubmenu: {
        const rows = root.rows;
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].hasChildren)
                return true;
        }
        return false;
    }

    readonly property real rowChrome: Config.trayMenuRowInset * 2
        + Config.trayMenuIconSize + Config.trayMenuRowGap
        + (root.anySubmenu ? Config.trayMenuIconSize + Config.trayMenuRowGap : 0)

    // Measured with FontMetrics in a plain binding over the *visible* rows, as
    // the launcher measures its own: at most trayMenuMaxRows string
    // measurements per rebuild, and reactive, which reading the delegates back
    // through `repeater.itemAt()` would not be (agent guide §6 pitfall 8).
    readonly property real rowsWidth: {
        let widest = 0;
        const rows = root.rows;

        for (let i = 0; i < rows.length; i++) {
            const entry = rows[i];
            if (entry.isSeparator)
                continue;

            widest = Math.max(widest, labelMetrics.advanceWidth(String(entry.text ?? "")));
        }

        return widest > 0 ? widest + root.rowChrome : 0;
    }

    readonly property real headerWidth: Config.trayMenuIndicatorSize
        + Config.trayMenuRowGap + titleMetrics.advanceWidth(root.title)
        + Config.trayMenuRowInset

    implicitWidth: Math.max(
        Config.trayMenuMinWidth - root.horizontalPadding * 2,
        Math.min(Config.trayMenuMaxWidth - root.horizontalPadding * 2,
                 Math.max(root.rowsWidth, root.headerWidth)))

    implicitHeight: Config.trayMenuHeaderHeight + Config.trayMenuHeaderGap
        + root.listHeight

    width: root.implicitWidth
    height: root.implicitHeight

    FontMetrics { id: labelMetrics; font.pixelSize: 13 }
    FontMetrics { id: titleMetrics; font.pixelSize: 12 }

    // Whose menu this is, and where in it we are. The island carries no back
    // buttons, so the header is what says that a submenu is a level: it reads
    // as a path, and the gesture out of it is the island's own.
    readonly property string title: {
        if (root.item === null)
            return "";

        const name = root.item.title !== "" ? root.item.title : root.item.id;

        if (root.path.length === 0)
            return name;

        const sub = root.path[root.path.length - 1];
        return name + " · " + String(sub.text ?? "");
    }

    // ---- activation -----------------------------------------------------

    function activate(entry) {
        if (!entry || !entry.enabled)
            return;

        IslandService.interact();

        // A submenu is a level, not an action
        if (entry.hasChildren) {
            IslandService.enterTrayMenu(entry);
            return;
        }

        // Asked before the trigger, not after: an application may rebuild its
        // menu in response to being clicked, and the entry this is holding can
        // be gone by the time the call returns.
        const checkable = entry.buttonType !== QsMenuButtonType.None;

        entry.triggered();

        // A checkable entry is a setting rather than a command: you may well
        // want to toggle a second one, and seeing the tick appear is the only
        // confirmation the menu gives that it worked. So those leave the menu
        // up. Everything else is something the user asked to happen, which
        // means the island has done its job and should get out of the way —
        // the same call, and the same reasoning, as finishLauncher().
        if (!checkable)
            IslandService.finishTrayMenu();
    }

    // An empty list is normally just a menu that has not arrived yet: the
    // first frame after a click is always empty, because AboutToShow and the
    // layout that answers it are a DBus round trip. Saying "no actions" that
    // early would be a wrong answer shown in the common case, so the message
    // waits for the round trip to have had its chance.
    property bool settled: false

    Timer {
        id: settle

        interval: Config.durationStandard
        repeat: false
        onTriggered: root.settled = true
    }

    function armSettle() {
        root.settled = false;
        settle.restart();
    }

    // The application quit with its menu on screen. There is nothing left to
    // render, so the surface takes itself down rather than showing a list that
    // no longer belongs to anything.
    Connections {
        target: SystemTray.items

        function onValuesChanged() {
            IslandService.dropTrayMenu(SystemTray.items.values);
        }
    }

    // Clicks on the menu's own background are content, not empty island space:
    // without this they fall through to the island's handler below the pill,
    // which dismisses the island (DI-036). Same guard StatusView and
    // LauncherView use, and it swallows the click deliberately — a near miss
    // beside a row must not close the menu, let alone the island.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
    }

    // The wheel scrolls the window through a long menu. It also has to
    // *consume* the wheel: the island's own handler sits below the pill and
    // reads anything it is left as a view cycle. `Qt.NoButton` keeps this to
    // wheel only, so row clicks still reach the rows above it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton

        // It carries a `clicked` signal like any MouseArea, so without this it
        // would be collected as a keyboard target covering the whole surface
        // (see IslandModule.collectKeyboardItems) — the media card's seek
        // track opts out the same way
        property bool keyboardSkip: true

        onWheel: wheel => {
            const dy = wheel.pixelDelta.y !== 0
                ? wheel.pixelDelta.y : wheel.angleDelta.y;
            if (dy === 0)
                return;

            IslandService.interact();
            root.scrollBy(dy < 0 ? 1 : -1);
        }
    }

    // ---- the header -----------------------------------------------------

    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Config.trayMenuHeaderHeight

        // The item's own icon in a circle, nested concentrically into the
        // panel's top-left corner exactly as the launcher's mode indicator is
        // (see the note on trayMenuRadius in Config). It is the one piece of
        // the surface that says which application you are looking at, so it
        // wears the application's artwork rather than a glyph.
        Rectangle {
            id: indicator

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            width: Config.trayMenuIndicatorSize
            height: Config.trayMenuIndicatorSize
            radius: width / 2
            color: Qt.alpha(Config.foregroundColor, 0.10)

            IconImage {
                anchors.centerIn: parent
                width: Config.trayMenuIconSize
                height: Config.trayMenuIconSize

                source: root.item !== null ? root.item.icon : ""
                asynchronous: true
            }
        }

        Text {
            anchors.left: indicator.right
            anchors.leftMargin: Config.trayMenuRowGap
            anchors.right: parent.right
            anchors.rightMargin: Config.trayMenuRowInset
            anchors.verticalCenter: parent.verticalCenter

            text: root.title
            font.pixelSize: 12
            color: Qt.alpha(Config.foregroundColor, 0.75)
            elide: Text.ElideRight
        }
    }

    // ---- the list -------------------------------------------------------

    Column {
        id: list

        anchors.top: header.bottom
        anchors.topMargin: Config.trayMenuHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.trayMenuRowSpacing

        Repeater {
            model: root.rows

            Item {
                id: slot

                required property var modelData

                readonly property bool separator: slot.modelData.isSeparator
                readonly property bool usable: !slot.separator && slot.modelData.enabled

                // Checkable entries wear their state where the icon would go:
                // a tick for a checkbox, a filled ring for a radio button, and
                // the empty shapes when they are off — so a menu of options
                // reads as a set rather than as a list of identical rows
                readonly property string stateIcon: {
                    const entry = slot.modelData;
                    if (entry.buttonType === QsMenuButtonType.CheckBox)
                        return entry.checkState === Qt.Checked ? "check" : "square";
                    if (entry.buttonType === QsMenuButtonType.RadioButton)
                        return entry.checkState === Qt.Checked ? "circle-dot" : "circle";
                    return "";
                }

                width: list.width
                height: root.entryHeight(slot.modelData)

                // A separator is a hairline inset to the rows' own text
                // column, so it divides the list rather than underlining it
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Config.trayMenuRowInset
                    anchors.rightMargin: Config.trayMenuRowInset

                    visible: slot.separator
                    height: 1
                    color: Qt.alpha(Config.foregroundColor, 0.15)
                }

                Rectangle {
                    anchors.fill: parent

                    visible: !slot.separator
                    radius: Config.trayMenuRowRadius
                    // Hover is a brightness step, like the launcher's rows: a
                    // monochrome list stays a list, whatever the application
                    // behind it looks like
                    color: area.containsMouse
                        ? Qt.alpha(Config.foregroundColor, 0.09) : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
                    }

                    Row {
                        id: content

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Config.trayMenuRowInset
                        anchors.rightMargin: Config.trayMenuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        spacing: Config.trayMenuRowGap

                        Item {
                            id: iconSlot

                            width: Config.trayMenuIconSize
                            height: Config.trayMenuIconSize
                            anchors.verticalCenter: parent.verticalCenter

                            // A Loader rather than a `visible:`-gated Icon,
                            // for the reason LauncherRow's artwork is one:
                            // bindings evaluate whether or not the item is
                            // visible, and Icon resolves its SVG path from
                            // `name` — so a hidden Icon on every
                            // non-checkable row would read `icons/.svg` and
                            // log a failure per row.
                            //
                            // Inside it, `color` must be opaque and the
                            // dimming must go through `opacity`: Icon
                            // substitutes `color.toString()` into the SVG, and
                            // a colour carrying alpha stringifies as
                            // #AARRGGBB, which is not the byte order SVG
                            // reads. Same note as LauncherRow's icons.
                            Loader {
                                id: state

                                anchors.centerIn: parent

                                readonly property string icon: slot.stateIcon
                                readonly property real dim: slot.usable ? 0.9 : 0.35

                                active: state.icon !== ""

                                sourceComponent: Component {
                                    Icon {
                                        name: state.icon
                                        size: 14
                                        color: Config.foregroundColor
                                        opacity: state.dim
                                    }
                                }
                            }

                            // The entry's own artwork, for the menus that ship
                            // it (a device list, an account list). Theme icon
                            // names and inline pixmaps both arrive as a source
                            // string Quickshell resolves, so IconImage takes
                            // it as-is.
                            IconImage {
                                anchors.fill: parent

                                visible: slot.stateIcon === ""
                                    && String(slot.modelData.icon ?? "") !== ""
                                source: slot.modelData.icon
                                asynchronous: true
                                opacity: slot.usable ? 1 : 0.35
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter

                            width: content.width - iconSlot.width - content.spacing
                                - (chevron.visible ? chevron.width + content.spacing : 0)
                            text: slot.modelData.text ?? ""
                            font.pixelSize: 13
                            color: Config.foregroundColor
                            opacity: slot.usable ? 1 : 0.35
                            elide: Text.ElideRight
                        }
                    }

                    // Points the way it goes: into the submenu, one level
                    // further in. The same glyph the tray toggle uses, so
                    // "there is more behind this" looks the same everywhere in
                    // the island.
                    Icon {
                        id: chevron

                        anchors.right: parent.right
                        anchors.rightMargin: Config.trayMenuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        visible: slot.modelData.hasChildren
                        name: "tray-chevron"
                        rotation: 180
                        size: 14
                        color: Config.foregroundColor
                        opacity: slot.usable ? 0.6 : 0.3
                    }

                    // Hidden rather than disabled for an entry the application
                    // greyed out, so it is out of the input path *and* out of
                    // the keyboard ring — which walks on `visible` alone, and
                    // for which `enabled: false` would not be enough anyway
                    // (agent guide §6 pitfall 1).
                    MouseArea {
                        id: area

                        anchors.fill: parent

                        visible: slot.usable
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton

                        // Takes no argument: the keyboard ring activates a
                        // MouseArea target by calling clicked(null), and this
                        // row does the same thing whichever input reached it
                        onClicked: root.activate(slot.modelData)
                    }
                }
            }
        }
    }

    // Empty state: a menu the application published as empty, or one that
    // never answered. One row's worth, so the surface still looks like a menu
    // rather than collapsing to a bare header.
    Item {
        anchors.top: header.bottom
        anchors.topMargin: Config.trayMenuHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right
        height: Config.trayMenuRowHeight

        visible: root.rows.length === 0

        Row {
            anchors.centerIn: parent
            spacing: Config.trayMenuRowGap

            // Opaque colour, dimmed with opacity — see the icon note above
            Icon {
                anchors.verticalCenter: parent.verticalCenter

                name: root.settled ? "x" : "coffee"
                size: 14
                color: Config.foregroundColor
                opacity: 0.4
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: root.settled ? "No actions" : "Opening…"
                font.pixelSize: 12
                color: Qt.alpha(Config.foregroundColor, 0.45)
            }
        }
    }
}
