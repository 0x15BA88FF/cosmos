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

// The menu behind an icon in the applications view, as a surface inside the
// island. Two sources, one surface:
//
//  - **a tray item** contributes its StatusNotifierItem menu, i.e. a DBusMenu
//    the application publishes — with submenus, checkable entries and
//    separators, and entries that come and go while it is open.
//  - **a pinned application** contributes its desktop actions: Open, plus
//    whatever the .desktop file declares (New Window, New Private Window…).
//
// They are one surface because to the user they are one thing — the menu
// behind an icon — and because that keeps the island with one menu *level*
// rather than two surfaces each needing their own place in the back stack.
// Which one is showing is IslandService.menuKind; the row accessors below are
// the only place the difference lives.
//
// An overlay view, not a cycle view: entered by right-clicking an icon, left
// through the island's back gesture, and panel-shaped while it is up.
//
// Rendering a DBusMenu here rather than in a popup window is deliberate:
// Quickshell hands the menu over as a *model* (QsMenuOpener.children), so this
// costs a list, while a second window would have to win keyboard and pointer
// focus away from the island and give them back — the problem
// WlrKeyboardFocus already makes hard enough once (DI-011).
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.menuPadding
    readonly property real verticalPadding: Config.menuPadding

    readonly property string kind: IslandService.menuKind
    readonly property var target: IslandService.menuTarget
    readonly property var path: IslandService.menuPath

    readonly property bool tray: root.kind === "tray"

    // ---- the tray menu model --------------------------------------------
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

        menu: root.tray && root.target !== null ? root.target.menu : null
    }

    QsMenuOpener {
        id: subOpener

        menu: root.path.length > 0 ? root.path[root.path.length - 1] : null
    }

    readonly property var opener: root.path.length > 0 ? subOpener : rootOpener

    // ---- the application menu model -------------------------------------

    // The windows this application currently has open, so the menu can offer
    // them. It is the reverse of the mapping WindowsService already does for
    // the launcher's window rows: Hyprland reports an app class, and that
    // class is matched back to a desktop entry. The match fails softly, so an
    // application whose class does not resemble its entry id simply contributes
    // no window rows rather than the wrong ones.
    readonly property var appWindows: {
        const entry = root.tray ? null : root.target;
        if (entry === null)
            return [];

        const windows = WindowsService.windows;
        const out = [];

        for (let i = 0; i < windows.length; i++) {
            const window = windows[i];
            if (WindowsService.entryForClass(window.appClass) === entry)
                out.push(window);
        }

        return out;
    }

    // Built here rather than in a service because there is no session state in
    // it: a desktop entry's actions are a property of the entry, its windows
    // are WindowsService's, and acting on either is a call. Nothing survives
    // the menu closing.
    //
    // Three groups, divided: launch it, the actions its .desktop file declares
    // (New Window, New Private Window…), and the windows it already has open.
    // Two of the five pinned applications here declare no actions at all, so
    // without the windows group their menu would be a single row.
    readonly property var appRows: {
        const entry = root.tray ? null : root.target;
        if (entry === null)
            return [];

        // Open first, always. It is what a left click on the icon does, so the
        // menu never has *fewer* options than the icon it came from.
        const out = [{
            text: "Open",
            glyph: "zap",
            icon: "",
            separator: false,
            run: () => entry.execute()
        }];

        const actions = entry.actions ?? [];

        if (actions.length > 0)
            out.push(root.appSeparator());

        for (let i = 0; i < actions.length; i++) {
            const action = actions[i];
            out.push({
                text: String(action.name !== "" ? action.name : action.id),
                glyph: "",
                icon: root.themeIcon(action.icon),
                separator: false,
                run: () => action.execute()
            });
        }

        const windows = root.appWindows;

        if (windows.length > 0)
            out.push(root.appSeparator());

        for (let i = 0; i < windows.length; i++) {
            const window = windows[i];
            out.push({
                // The window's own title, which is what tells two windows of
                // the same application apart
                text: String(window.title ?? ""),
                glyph: "app-window-mac",
                icon: "",
                separator: false,
                run: () => WindowsService.focus(window.address)
            });
        }

        return out;
    }

    function appSeparator() {
        return { text: "", glyph: "", icon: "", separator: true, run: () => {} };
    }

    // A theme icon name, an absolute path, or "" — resolved the way AppIcon
    // resolves an entry's icon, because `iconPath(name)` without the check
    // returns a URL whichever way the lookup went and the image provider then
    // paints its own broken-image chequerboard. See AppIcon for the full note.
    function themeIcon(name) {
        const text = String(name ?? "");
        if (text === "")
            return "";

        if (text.startsWith("/"))
            return "file://" + text;

        return Quickshell.iconPath(text, true);
    }

    // ---- the rows, whichever source they came from ----------------------

    readonly property var published: {
        if (!root.tray)
            return root.appRows;

        return root.opener.children !== null ? root.opener.children.values : [];
    }

    // Applications publish separators generously — measured: blueman's menu
    // has two in a row and one at the end, which is two of the nine visible
    // rows spent on dividers that divide nothing. Adjacent, leading and
    // trailing separators are dropped, which is also what a native menu does
    // with them.
    readonly property var entries: {
        const raw = root.published;
        const out = [];

        for (let i = 0; i < raw.length; i++) {
            const row = raw[i];

            if (root.isSeparator(row)
                && (out.length === 0 || root.isSeparator(out[out.length - 1])))
                continue;

            out.push(row);
        }

        if (out.length > 0 && root.isSeparator(out[out.length - 1]))
            out.pop();

        return out;
    }

    // ---- row accessors ---------------------------------------------------
    //
    // The whole of the difference between the two sources. A tray row is a
    // live QsMenuEntry whose properties change under it; an application row is
    // a plain object built once. Reading through functions keeps both
    // reactive — a property read inside a called function is still a binding
    // dependency — and keeps the delegate from branching in six places.

    function isSeparator(row) {
        if (!row)
            return false;

        return root.tray ? row.isSeparator === true : row.separator === true;
    }

    function rowEnabled(row) {
        if (!row)
            return false;

        return root.tray ? row.enabled : true;
    }

    function rowText(row) {
        return row ? String(row.text ?? "") : "";
    }

    function rowSubmenu(row) {
        return root.tray && row ? row.hasChildren === true : false;
    }

    // The entry's own artwork, for the menus and actions that ship it (a
    // device list, an account list, a browser's private-window action)
    function rowIcon(row) {
        if (!row)
            return "";

        return String((root.tray ? row.icon : row.icon) ?? "");
    }

    // A glyph from the island's own icon set, for rows that have no artwork
    // and still want to say what they are
    function rowGlyph(row) {
        return !root.tray && row ? String(row.glyph ?? "") : "";
    }

    // Checkable entries wear their state where the icon would go: a tick for a
    // checkbox, a filled ring for a radio button, and the empty shapes when
    // they are off — so a menu of options reads as a set rather than as a list
    // of identical rows
    function rowState(row) {
        if (!root.tray || !row)
            return "";

        if (row.buttonType === QsMenuButtonType.CheckBox)
            return row.checkState === Qt.Checked ? "check" : "square";
        if (row.buttonType === QsMenuButtonType.RadioButton)
            return row.checkState === Qt.Checked ? "circle-dot" : "circle";

        return "";
    }

    // ---- the visible window ---------------------------------------------
    //
    // Long menus scroll rather than growing the island past
    // Config.menuMaxRows, on the same reasoning as the launcher's row cap:
    // the island is a pill, and a menu you have to read as a panel has stopped
    // being one. The window is a slice rather than a Flickable so that only
    // the rows on screen exist as items — which is also what keeps the
    // keyboard ring walking exactly what the user can see.
    property int windowStart: 0

    readonly property int maxStart:
        Math.max(0, root.entries.length - Config.menuMaxRows)

    readonly property var rows:
        root.entries.slice(root.windowStart, root.windowStart + Config.menuMaxRows)

    // Entering or leaving a submenu is a new list; start at its top
    onPathChanged: {
        root.windowStart = 0;
        root.armSettle();
    }

    // A different icon's menu is a new list too
    onTargetChanged: {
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

    function entryHeight(row) {
        return root.isSeparator(row)
            ? Config.menuSeparatorHeight : Config.menuRowHeight;
    }

    readonly property real listHeight: {
        const rows = root.rows;
        if (rows.length === 0)
            return Config.menuRowHeight;

        let total = 0;
        for (let i = 0; i < rows.length; i++)
            total += root.entryHeight(rows[i]);

        return total + (rows.length - 1) * Config.menuRowSpacing;
    }

    // Whether any visible row owns a submenu, i.e. whether the trailing
    // chevron slot is in use. Reserved for the whole list or for none of it, so
    // the text column does not change width row by row
    readonly property bool anySubmenu: {
        const rows = root.rows;
        for (let i = 0; i < rows.length; i++) {
            if (root.rowSubmenu(rows[i]))
                return true;
        }
        return false;
    }

    readonly property real rowChrome: Config.menuRowInset * 2
        + Config.menuIconSize + Config.menuRowGap
        + (root.anySubmenu ? Config.menuIconSize + Config.menuRowGap : 0)

    // Measured with FontMetrics in a plain binding over the *visible* rows, as
    // the launcher measures its own: at most menuMaxRows string
    // measurements per rebuild, and reactive, which reading the delegates back
    // through `repeater.itemAt()` would not be (agent guide §6 pitfall 8).
    readonly property real rowsWidth: {
        let widest = 0;
        const rows = root.rows;

        for (let i = 0; i < rows.length; i++) {
            const row = rows[i];
            if (root.isSeparator(row))
                continue;

            widest = Math.max(widest, labelMetrics.advanceWidth(root.rowText(row)));
        }

        return widest > 0 ? widest + root.rowChrome : 0;
    }

    readonly property real headerWidth: Config.menuIndicatorSize
        + Config.menuRowGap + titleMetrics.advanceWidth(root.title)
        + Config.menuRowInset

    implicitWidth: Math.max(
        Config.menuMinWidth - root.horizontalPadding * 2,
        Math.min(Config.menuMaxWidth - root.horizontalPadding * 2,
                 Math.max(root.rowsWidth, root.headerWidth)))

    implicitHeight: Config.menuHeaderHeight + Config.menuHeaderGap
        + root.listHeight

    width: root.implicitWidth
    height: root.implicitHeight

    FontMetrics { id: labelMetrics; font.pixelSize: 13 }
    FontMetrics { id: titleMetrics; font.pixelSize: 12 }

    // ---- whose menu this is ---------------------------------------------

    // A tray item's name.
    //
    // StatusNotifierItem's `title` is optional and plenty of applications
    // leave it empty — measured: Vesktop publishes the id
    // "vesktop_status_icon_1" and no title at all, so the header named the
    // *icon* rather than the application. So: the title it published, else the
    // tooltip's title, else the desktop entry its id points at, else the id
    // made presentable.
    function trayName(item) {
        if (item.title !== "")
            return item.title;
        if (item.tooltipTitle !== "")
            return item.tooltipTitle;

        const id = String(item.id ?? "");

        // The full id first: it is what the application actually chose, and a
        // heuristic lookup on a shortened one can match the wrong entry.
        const direct = DesktopEntries.heuristicLookup(id);
        if (direct !== null)
            return direct.name;

        // Then the id with the decoration applications hang off their own name
        // removed — "vesktop_status_icon_1" is vesktop, "foo-tray" is foo.
        const base = id
            .replace(/[-_ ]?status[-_ ]?icon.*$/i, "")
            .replace(/[-_ ]?(tray|indicator|applet)$/i, "")
            .replace(/[-_ ]?\d+$/, "");

        if (base !== "" && base !== id) {
            const stripped = DesktopEntries.heuristicLookup(base);
            if (stripped !== null)
                return stripped.name;
        }

        const pretty = (base !== "" ? base : id).replace(/[-_]+/g, " ").trim();
        return pretty !== ""
            ? pretty.charAt(0).toUpperCase() + pretty.slice(1) : id;
    }

    // The header line: who the menu belongs to, and where in it we are. The
    // island carries no back buttons, so this is what says that a submenu is a
    // level — it reads as a path, and the gesture out of it is the island's
    // own.
    readonly property string title: {
        if (root.target === null)
            return "";

        const name = root.tray
            ? root.trayName(root.target) : String(root.target.name ?? "");

        if (root.path.length === 0)
            return name;

        const sub = root.path[root.path.length - 1];
        return name + " · " + String(sub.text ?? "");
    }

    // ---- activation -----------------------------------------------------

    function activate(row) {
        if (!row || root.isSeparator(row) || !root.rowEnabled(row))
            return;

        IslandService.interact();

        if (!root.tray) {
            row.run();
            IslandService.finishMenu();
            return;
        }

        // A submenu is a level, not an action
        if (row.hasChildren) {
            IslandService.enterMenu(row);
            return;
        }

        // Asked before the trigger, not after: an application may rebuild its
        // menu in response to being clicked, and the entry this is holding can
        // be gone by the time the call returns.
        const checkable = row.buttonType !== QsMenuButtonType.None;

        row.triggered();

        // A checkable entry is a setting rather than a command: you may well
        // want to toggle a second one, and seeing the tick appear is the only
        // confirmation the menu gives that it worked. So those leave the menu
        // up. Everything else is something the user asked to happen, which
        // means the island has done its job and should get out of the way —
        // the same call, and the same reasoning, as finishLauncher().
        if (!checkable)
            IslandService.finishMenu();
    }

    // An empty list is normally just a tray menu that has not arrived yet: the
    // first frame after a click is always empty, because AboutToShow and the
    // layout that answers it are a DBus round trip. Saying "no actions" that
    // early would be a wrong answer shown in the common case, so the message
    // waits for the round trip to have had its chance. (An application menu is
    // never empty — it always has Open — so this only ever applies to a tray
    // item.)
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
        height: Config.menuHeaderHeight

        // The icon the menu was opened from, in a circle nested
        // concentrically into the panel's top-left corner exactly as the
        // launcher's mode indicator is (see the note on menuRadius in
        // Config). It is the one piece of the surface that says *which*
        // application you are looking at, so it wears the application's own
        // artwork rather than a glyph.
        Rectangle {
            id: indicator

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            width: Config.menuIndicatorSize
            height: Config.menuIndicatorSize
            radius: width / 2
            color: Qt.alpha(Config.foregroundColor, 0.10)

            // A tray item publishes an icon of its own, which is the one the
            // tray row is showing and so the one the user clicked.
            IconImage {
                anchors.centerIn: parent
                width: Config.menuIconSize
                height: Config.menuIconSize

                visible: root.tray
                source: root.tray && root.target !== null ? root.target.icon : ""
                asynchronous: true
            }

            // A pinned application brings a desktop entry, so it gets the same
            // artwork (and the same fallback) the pins row draws it with.
            //
            // A Loader because AppIcon resolves an icon path from the entry,
            // and bindings evaluate whether or not the item is visible.
            Loader {
                id: appArtwork

                anchors.centerIn: parent
                width: Config.menuIndicatorSize - 6
                height: Config.menuIndicatorSize - 6

                readonly property var entry: root.tray ? null : root.target

                active: appArtwork.entry !== null

                sourceComponent: Component {
                    AppIcon { entry: appArtwork.entry }
                }
            }
        }

        Text {
            anchors.left: indicator.right
            anchors.leftMargin: Config.menuRowGap
            anchors.right: parent.right
            anchors.rightMargin: Config.menuRowInset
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
        anchors.topMargin: Config.menuHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.menuRowSpacing

        Repeater {
            model: root.rows

            Item {
                id: slot

                required property var modelData

                readonly property bool separator: root.isSeparator(slot.modelData)
                readonly property bool usable:
                    !slot.separator && root.rowEnabled(slot.modelData)
                readonly property string stateIcon: root.rowState(slot.modelData)
                readonly property string glyph: root.rowGlyph(slot.modelData)
                readonly property string artwork: root.rowIcon(slot.modelData)

                width: list.width
                height: root.entryHeight(slot.modelData)

                // A separator is a hairline inset to the rows' own text
                // column, so it divides the list rather than underlining it
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Config.menuRowInset
                    anchors.rightMargin: Config.menuRowInset

                    visible: slot.separator
                    height: 1
                    color: Qt.alpha(Config.foregroundColor, 0.15)
                }

                Rectangle {
                    anchors.fill: parent

                    visible: !slot.separator
                    radius: Config.menuRowRadius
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
                        anchors.leftMargin: Config.menuRowInset
                        anchors.rightMargin: Config.menuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        spacing: Config.menuRowGap

                        Item {
                            id: iconSlot

                            width: Config.menuIconSize
                            height: Config.menuIconSize
                            anchors.verticalCenter: parent.verticalCenter

                            // A Loader rather than a `visible:`-gated Icon,
                            // for the reason LauncherRow's artwork is one:
                            // bindings evaluate whether or not the item is
                            // visible, and Icon resolves its SVG path from
                            // `name` — so a hidden Icon on every row without
                            // a glyph would read `icons/.svg` and log a
                            // failure per row.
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

                                readonly property string icon:
                                    slot.stateIcon !== "" ? slot.stateIcon : slot.glyph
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

                            // Theme icon names and inline pixmaps both arrive
                            // as a source string Quickshell resolves, so
                            // IconImage takes it as-is.
                            IconImage {
                                anchors.fill: parent

                                visible: !state.active && slot.artwork !== ""
                                source: slot.artwork
                                asynchronous: true
                                opacity: slot.usable ? 1 : 0.35
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter

                            width: content.width - iconSlot.width - content.spacing
                                - (chevron.visible ? chevron.width + content.spacing : 0)
                            text: root.rowText(slot.modelData)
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
                        anchors.rightMargin: Config.menuRowInset
                        anchors.verticalCenter: parent.verticalCenter

                        visible: root.rowSubmenu(slot.modelData)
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

                        // The corner this row's background actually wears, so
                        // the keyboard ring traces the row instead of guessing
                        // a capsule from its proportions (see
                        // IslandModule.selectionRing)
                        property real keyboardRadius: Config.menuRowRadius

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
        anchors.topMargin: Config.menuHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right
        height: Config.menuRowHeight

        visible: root.rows.length === 0

        Row {
            anchors.centerIn: parent
            spacing: Config.menuRowGap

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
