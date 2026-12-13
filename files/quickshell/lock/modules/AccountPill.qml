import Quickshell
import QtQuick

import "../config"

// Whose session is locked: a silhouette and the account name.
//
// A readout and not a control. There is one account on this machine, so a user
// pill that opened a chooser would open a list of one — and on a lock screen
// the name is there to say which password is wanted, not to pick a different
// one.
//
// It replaced an 86px monogram disc above the field. The monogram was chosen
// over a silhouette on the reasoning that a letter says more than a generic
// glyph does, which holds at 86px and stops holding at 15: a single letter in a
// capsule beside three other capsules reads as a label that lost its icon.
BarPill {
    id: root

    // `USER` rather than PAM's idea of it, because the name is on screen before
    // any conversation has started; `Auth`'s PamContext is left to default to
    // the same account.
    readonly property string account: {
        const user = Quickshell.env("USER");
        return user !== "" ? user : Quickshell.env("LOGNAME");
    }

    Icon {
        anchors.verticalCenter: parent.verticalCenter

        name: "user"
        color: Theme.mutedForeground
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter

        text: root.account
        font.pixelSize: Theme.barTextSize
        font.weight: Font.Medium
        // Full white where the two pills beside it are dimmed: of the things in
        // the bar this is the only one that is a fact about the session rather
        // than a control, and it ranks above them for being read once.
        color: Theme.foreground
    }
}
