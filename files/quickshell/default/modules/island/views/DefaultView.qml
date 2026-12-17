import QtQuick
import QtQuick.Layouts

import "../indicators"
import "../../../services"

RowLayout {
    id: root

    // Between the three groups — the status pair, the clock, the connectivity
    // pair. Wider than the 4 *inside* each group, which is the whole job of
    // this number: the gaps have to say which widgets belong together, and at
    // 4 everywhere the row read as six evenly spaced circles with a clock
    // dropped in. The clock group carries its own capsule padding on top.
    readonly property int groupGap: 8

    spacing: 0

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.groupGap
        spacing: 4

        SystemStatusIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.openStatus()
        }

        // There is no capture indicator in this row any more, and it is not
        // an omission. It was only ever visible while something was recording
        // — and that is now exactly when this whole view is not: the recording
        // view takes cell 0 of the cycle for the length of a capture
        // (IslandService.views), so an indicator here could never be seen
        // again. What it did, the view does with room to spare: the same red
        // dot, plus what is being captured, how long it has been going, and
        // the same click into the control centre's Tools page.

        MediaIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: {
                IslandService.interact();
                IslandService.expandMedia();
            }
        }
    }

    // The clock, and everything the clock panel has to say while it is shut:
    // the weather, whatever is counting, an alarm that is close, a list with
    // something left on it. One widget rather than one per thing — see
    // ClockIndicator, which is the third application of the move
    // SystemStatusIndicator and ConnectivityIndicator already make, and the
    // first where the grouping matters more than the saving: these all open
    // the *same* surface on different tabs, and four loose widgets in a row
    // said nothing about that.
    //
    // `fillWidth` so the group is the thing that takes up the slack between
    // the two icon groups, which is what keeps the clock centred in the pill
    // whatever is beside it.
    ClockIndicator {
        Layout.alignment: Qt.AlignVCenter
        Layout.fillWidth: true

        onActivated: page => {
            IslandService.openClock();
            ClockPanelService.showPage(page);
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.groupGap
        spacing: 4

        // The compact summary of the radios opens the panel that controls
        // them, exactly as the status indicator opens the status view and the
        // media indicator opens the media card: each compact indicator in this
        // row is the way into its own expanded surface.
        ConnectivityIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.openControl()
        }

        NotificationIndicator {
            Layout.alignment: Qt.AlignVCenter
            onClicked: {
                NotificationService.togglePanel();
                IslandService.interact();
            }
        }
    }
}
