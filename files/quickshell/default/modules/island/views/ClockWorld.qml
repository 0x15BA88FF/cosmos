// The city and zone Repeaters read ids from this file — `root`, `column`,
// `zoneList`. Bound makes those captures explicit and checked at compile time
// rather than resolved through the creation context at runtime (DI-021), and
// every model property they read is declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's fifth view: what time it is somewhere else.
//
// One row per city — a display name and an IANA zone — with the local time on
// the right and how far away it is on the left. The arithmetic and the zone
// resolution are WorldClockService's; this draws the answer.
//
// Two modes in one page, like the alarms and notes views: the **list**, and a
// **picker** for adding a city. `Config.worldClocks` is the seed for that list
// and no longer the whole of it — a page with a plus on it whose additions
// vanished at the next restart would be worse than a page with no plus.
//
// No title. The tab rail says which view this is and the rows say what they
// are; the plus and the re-resolve are in the panel's bar with every other
// page's actions (ClockBarActions).
Item {
    id: root

    readonly property bool adding: ClockPanelService.worldFormOpen

    // Whether the search field holds the keyboard, forwarded up to the island
    // through ClockView — see IslandModule.keyboardActive.
    readonly property bool inputFocused: search.activeFocus

    // The zones matching what has been typed. Recomputed on the term rather
    // than filtered in a delegate, because the catalogue is ~600 strings and a
    // delegate that filtered would walk all of them once per visible row.
    readonly property var matches: root.adding
        ? WorldClockService.searchZones(search.text) : []

    // The catalogue is listed on first ask rather than at startup — it is a
    // directory walk for a form most sessions never open — and the ask is
    // *the form opening*, not the button being pressed. The difference is the
    // IPC: `clock worldForm true` sets the same flag without going through
    // `beginAdd`, and a picker reached that way offered nothing to pick from.
    // `listZones` is idempotent, so this costs a function call per open.
    onAddingChanged: if (root.adding) WorldClockService.listZones();

    function beginAdd(): void {
        search.text = "";
        ClockPanelService.openWorldForm();

        // The field takes the keyboard, like the alarm form's and unlike the
        // task input: this form is *only* a search box, so there is nothing
        // else here to do. `callLater` because it is still invisible on the
        // frame the flag flips, and an invisible item cannot take focus.
        Qt.callLater(() => search.forceActiveFocus());
    }

    function commit(zone: string): void {
        WorldClockService.add("", zone);
        search.focus = false;
        ClockPanelService.closeWorldForm();
    }

    // The page went off screen with the picker still up — paged away, or the
    // island hid. Leaving it open would mean coming back to a search box with
    // last week's term in it.
    onVisibleChanged: {
        if (!root.visible && root.adding) {
            search.focus = false;
            ClockPanelService.closeWorldForm();
        }
    }

    // What the panel's wheel scrolls while this page is up: the clocks, or the
    // picker's matches once it is open. ClockView owns the arithmetic (see its
    // `scrollList`).
    readonly property Flickable listFlick: root.adding ? zoneScroll : flick

    // ---- the list ----------------------------------------------------------

    Flickable {
        id: flick

        anchors.fill: parent

        visible: !root.adding
        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000

        readonly property bool scrollable: flick.contentHeight > flick.height

        Column {
            id: column

            width: flick.width
            spacing: 6

            // Top-aligned, always. It used to centre itself while the cities
            // fit, which read well with exactly three of them and badly with
            // anything else: the first row moved every time one was added, and
            // it put this page's content at a different height from the
            // alarms, tasks and notes lists next to it. A list starts at the
            // top of the page it is on.

            Repeater {
                model: WorldClockService.cities

                Item {
                    id: city

                    required property var modelData

                    width: column.width
                    height: Config.clockCityHeight

                    Column {
                        anchors.left: parent.left
                        anchors.right: time.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        spacing: 2

                        Text {
                            width: parent.width

                            text: city.modelData.name
                            font.pixelSize: 13
                            font.bold: true
                            color: Config.foregroundColor
                            elide: Text.ElideRight
                        }

                        // "Today, +1h". One line, because the day and the
                        // distance are one fact about where this city is
                        // relative to here — and a city whose zone the system
                        // could not resolve says so rather than showing a
                        // confident, wrong "same time".
                        Text {
                            width: parent.width

                            text: city.modelData.known
                                ? city.modelData.day + ", " + city.modelData.offset
                                : "zone not found"
                            font.pixelSize: 11
                            color: Qt.alpha(Config.foregroundColor,
                                            city.modelData.known ? 0.5 : 0.35)
                            elide: Text.ElideRight
                        }
                    }

                    // The time, which is what the view is for: the largest
                    // thing on the row, and the thing the eye lands on.
                    Text {
                        id: time

                        anchors.right: drop.left
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter

                        text: WorldClockService.ready ? city.modelData.time : "--:--"
                        font.pixelSize: 22
                        font.bold: true
                        color: Config.foregroundColor
                        opacity: city.modelData.known ? 1 : 0.4
                    }

                    // A list you can add to is a list you can get wrong, so
                    // every row carries its own way out. A real target rather
                    // than a hover-only secret, which is the rule the task and
                    // alarm rows set — and a plain click rather than a hold,
                    // because re-adding a city is a search and two taps.
                    IconButton {
                        id: drop

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: 22
                        height: 22

                        icon: "trash-2"
                        iconSize: 12
                        buttonColor: "transparent"
                        hoverColor: Qt.alpha(Config.dangerColor, 0.45)

                        onClicked: {
                            IslandService.interact();
                            WorldClockService.remove(city.modelData.zone);
                        }

                        Tooltip { text: "Remove " + city.modelData.name }
                    }
                }
            }
        }
    }

    // ---- the picker ---------------------------------------------------------
    //
    // A search box and the zones that match it. A *search* rather than a list
    // of continents to drill through, because the database is six hundred
    // zones deep and three of them are the ones anybody wants: typing "tokyo"
    // is one gesture where Asia → T → Tokyo is three.
    Item {
        id: picker

        anchors.fill: parent

        visible: root.adding

        Rectangle {
            id: field

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right

            height: Config.clockTaskInputHeight
            radius: height / 2

            color: search.activeFocus
                ? Qt.alpha(Config.foregroundColor, 0.16)
                : Qt.alpha(Config.foregroundColor, 0.08)

            Behavior on color {
                ColorAnimation {
                    duration: Config.durationQuick
                    easing.type: Config.easingStandard
                }
            }

            TextInput {
                id: search

                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                font.pixelSize: 12
                color: Config.foregroundColor
                selectByMouse: true
                selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
                selectedTextColor: Config.backgroundColor
                clip: true

                // Enter takes the first match, which is what Enter means in a
                // search box with a ranked list under it. Escape hands the
                // keyboard back to the island rather than closing the form —
                // the same rule the task input and the alarm label follow.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (root.matches.length > 0) {
                            IslandService.interact();
                            root.commit(root.matches[0]);
                        }

                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Escape) {
                        search.focus = false;
                        event.accepted = true;
                    }
                }

                Text {
                    anchors.fill: parent

                    // Shown whenever the field is empty, focused or not. It
                    // used to hide on focus — and this field takes focus the
                    // instant it appears, so the hint was never once seen.
                    visible: search.text === ""
                    text: "Search a city or zone"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // The matches scroll rather than being capped at five, now that the
        // panel's wheel reaches them: `searchZones` still ranks and the field
        // is still how you narrow, but a term with a dozen hits is a term you
        // can look through instead of one you have to guess harder at.
        Flickable {
            id: zoneScroll

            anchors.top: field.bottom
            anchors.topMargin: Config.clockHeaderGap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            contentHeight: zoneList.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickDeceleration: 4000

        Column {
            id: zoneList

            width: zoneScroll.width

            spacing: 2

            Repeater {
                model: root.matches

                Item {
                    id: zone

                    required property string modelData

                    width: zoneList.width
                    height: Config.clockZoneRowHeight

                    // Hover only, and no resting fill. A row here is a *result*
                    // rather than a control: five tinted capsules under a search
                    // box read as five buttons you have to choose between, where
                    // what is wanted is a list you run your eye down. The hover
                    // tint is the whole affordance, and it is enough because the
                    // cursor is already on its way.
                    Rectangle {
                        anchors.fill: parent

                        radius: Config.clockZoneRowRadius

                        color: zoneArea.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.16) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.durationQuick
                                easing.type: Config.easingStandard
                            }
                        }
                    }

                    // The city first and its area after it, dimmed: the city is
                    // what was typed and what the row will be called, and
                    // "Tokyo · Asia" is the order that question is asked in.
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter

                        text: WorldClockService.zoneWord(zone.modelData)
                        font.pixelSize: 12
                        font.bold: true
                        color: Config.foregroundColor
                        elide: Text.ElideRight
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter

                        text: String(zone.modelData).split("/")[0].replace(/_/g, " ")
                        font.pixelSize: 10
                        color: Qt.alpha(Config.foregroundColor, 0.4)
                    }

                    MouseArea {
                        id: zoneArea

                        anchors.fill: parent

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        property real keyboardRadius: Config.clockZoneRowRadius

                        // Takes no argument: the keyboard ring activates a
                        // MouseArea target by calling clicked(null)
                        onClicked: {
                            IslandService.interact();
                            root.commit(zone.modelData);
                        }

                        Tooltip { text: zone.modelData }
                    }
                }
            }
        }
        }

        // The catalogue has not arrived, or nothing matches. One line where the
        // rows would be, like every other empty state in the island.
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: field.bottom
            anchors.topMargin: 28

            visible: root.matches.length === 0
            text: WorldClockService.zonesReady
                ? "No zone matches that"
                : "Reading the zone database…"
            font.pixelSize: 12
            color: Qt.alpha(Config.foregroundColor, 0.35)
        }
    }

    // No cities at all — the seeded list was emptied. One line where the rows
    // would be, like every other empty state in the island: a blank page reads
    // as a view that failed rather than one with nothing to say.
    Text {
        anchors.centerIn: parent

        visible: !root.adding && WorldClockService.cities.length === 0
        text: "No cities yet"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
