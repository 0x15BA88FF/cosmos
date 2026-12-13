import Quickshell
import Quickshell.Wayland
import QtQuick

import "modules"
import "services"

// The lock screen, and a *separate* Quickshell configuration from the shell in
// `../default` on purpose.
//
// ext-session-lock-v1 is deliberately fail-secure: if the client holding the
// lock dies, the compositor keeps the session locked and keeps blocking input,
// with no way back except a TTY. Sharing a process with the island would mean
// that every island reload, and every QML slip in a view the lock never draws,
// could strand the session. So the lock runs on its own, imports none of the
// island's fifty-one services, and is small enough to read in one sitting.
//
// Started with `quickshell -n -c lock`: `-n` exits immediately when a lock is
// already up, which is exactly the `pidof hyprlock ||` guard the hypridle and
// swayidle configs used to need around a lock binary.
Scope {
    // **The lock must never reload itself.** Measured: with the config watched,
    // touching any file under it while the lock is up makes Quickshell build a
    // second surface for an output that already has one, and the compositor
    // answers with `ext_session_lock_v1 error 3: session lock surface already
    // created for the given output` and drops the connection. A dropped
    // connection is a dead lock client, and a dead lock client under
    // ext-session-lock means a session locked with no way back but a TTY.
    //
    // Harmless in production, where the config is a read-only store symlink
    // that cannot change — and not harmless at all under `my.liveFilesRoot`,
    // which points the same path at a mutable checkout precisely so that edits
    // hot-reload. Editing the island while the screen is locked would then
    // strand the session. So the lock opts out: it is a program that runs for a
    // few seconds at a time, and nothing is lost by making it load its QML once.
    Component.onCompleted: Quickshell.watchFiles = false

    WlSessionLock {
        // Taken at startup, and given back only once PAM says so. Nothing is
        // gated behind a load here: a lock that paints its surface before it
        // takes the lock leaves a window of unlocked session, however short.
        locked: !Auth.authenticated

        // One surface per screen, created by the protocol rather than by us.
        // They share `Auth`, so the password is one buffer and one PAM
        // conversation no matter which screen you type on.
        LockSurface {}
    }

    // Having unlocked, go away.
    //
    // Not optional housekeeping: `-n` refuses to start while an instance of
    // this config is running, so a lock that unlocks and then lingers turns
    // every later lock request into a silent no-op — the idle timer fires, the
    // new process exits with "already running", and the screen never locks
    // again for the rest of the session. An unlock that leaks a process is a
    // security bug, not a tidiness one.
    //
    // A timer and not `Quickshell.lastWindowClosed`, which was the obvious
    // hook and is the wrong one: measured, it never fires for this config at
    // all, because a `WlSessionLockSurface` is not a window in the sense that
    // signal means. The delay is there so the event loop gets one turn to
    // flush `unlock_and_destroy` to the compositor first — a client that dies
    // before that request lands leaves the session locked behind it, which is
    // the exact failure this whole file is arranged to avoid.
    Timer {
        running: Auth.authenticated
        interval: 120

        onTriggered: Qt.quit()
    }
}
