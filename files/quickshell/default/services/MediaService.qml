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

    readonly property real position: player && player.positionSupported
        ? player.position : 0

    readonly property real length: player && player.lengthSupported
        ? player.length : 0

    readonly property string album: player ? (player.trackAlbum ?? "") : ""

    readonly property bool canSeek: player !== null && player.canSeek && hasProgress

    readonly property bool canGoNext: player !== null && player.canGoNext

    readonly property bool canGoPrevious: player !== null && player.canGoPrevious

    readonly property bool canToggle: player !== null && player.canTogglePlaying

    // Player controls live here so every view drives the same selected player
    function togglePlaying() {
        if (root.player && root.player.canTogglePlaying)
            root.player.togglePlaying();
    }

    function next() {
        if (root.player && root.player.canGoNext)
            root.player.next();
    }

    function previous() {
        if (root.player && root.player.canGoPrevious)
            root.player.previous();
    }

    // Seek to a fraction of the track; MPRIS position is writable, but its
    // change is not a notifiable property, so poke the binding afterwards
    function seekTo(fraction) {
        if (!root.player || !root.player.canSeek || !root.hasProgress)
            return;

        const f = Math.max(0, Math.min(1, fraction));
        root.player.position = f * root.player.length;
        root.player.positionChanged();
    }

    function pad2(value) {
        return value < 10 ? "0" + value : "" + value;
    }

    // Clock-style time for the card: m:ss, or h:mm:ss for long tracks
    function formatTime(seconds) {
        const total = Math.max(0, Math.round(seconds || 0));
        const hours = Math.floor(total / 3600);

        if (hours > 0) {
            const minutes = Math.floor((total % 3600) / 60);
            return hours + ":" + root.pad2(minutes) + ":" + root.pad2(total % 60);
        }

        return Math.floor(total / 60) + ":" + root.pad2(total % 60);
    }

    // MPRIS position is not a notifiable property, so poke it on a timer
    // while playing to make the progress binding re-evaluate
    Timer {
        interval: 500
        running: root.playing
        repeat: true
        onTriggered: root.player.positionChanged()
    }
}
