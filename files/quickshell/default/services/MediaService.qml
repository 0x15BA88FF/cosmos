pragma Singleton

import Quickshell
import Quickshell.Services.Mpris
import QtQuick

Singleton {
    id: root

    readonly property var player: {
        const list = Mpris.players.values;
        let fallback = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (p.isPlaying)
                return p;
            if (!fallback && p.playbackState !== MprisPlaybackState.Stopped)
                fallback = p;
        }
        return fallback;
    }

    readonly property bool playing: player !== null && player.isPlaying

    readonly property string artUrl: player ? (player.trackArtUrl ?? "") : ""

    readonly property string trackTitle: player ? (player.trackTitle ?? "") : ""

    readonly property string trackArtist: player ? (player.trackArtist ?? "") : ""

    readonly property bool hasProgress: player !== null
        && player.positionSupported
        && player.lengthSupported
        && player.length > 0

    readonly property real progress: hasProgress
        ? Math.max(0, Math.min(1, player.position / player.length))
        : 0

    // MPRIS position is not a notifiable property, so poke it on a timer
    // while playing to make the progress binding re-evaluate
    Timer {
        interval: 500
        running: root.playing
        repeat: true
        onTriggered: root.player.positionChanged()
    }
}
