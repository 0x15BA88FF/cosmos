pragma Singleton

import Quickshell
import Quickshell.Services.Pam
import QtQuick

// The one PAM conversation, and the one password buffer behind it.
//
// A singleton rather than state inside the surface because
// `WlSessionLockSurface` is instantiated once per screen: a context per surface
// would mean two independent conversations racing each other, each with half of
// what was typed. Here there is one buffer and one `PamContext` whichever
// screen has the keyboard.
//
// `config` names `/etc/pam.d/cosmos-lock`, declared by modules/quickshell.nix.
// Without that file PAM has no stack to run and `start()` fails outright, which
// is why a missing service shows as "Authentication unavailable" rather than as
// a password that is never right.
Singleton {
    id: root

    // What has been typed, shared across surfaces. Cleared on every verdict,
    // success or not: a rejected password must not stay in memory, and must not
    // stay on screen for the next attempt either.
    property string password: ""

    // Set once and never unset. shell.qml holds the lock open on the inverse of
    // this, so flipping it is the unlock.
    property bool authenticated: false

    // A verdict is pending. The field goes read-only on this, because pam_unix
    // sits on a failure for a couple of seconds and a field that still accepts
    // keystrokes through that delay loses them.
    readonly property bool busy: pam.active

    // What to say under the field: "" when there is nothing to say. Only ever
    // carries errors — PAM's own prompt is "Password: ", which is already what
    // the placeholder says, so echoing it would be telling the user something
    // they are looking at.
    property string message: ""

    // Whether `message` is a *fault* rather than a verdict.
    //
    // The two are different kinds of thing and the lock now shows them
    // differently. A wrong password is a state of the attempt, and the field
    // says so by turning red — no words, because "Incorrect password" under a
    // field full of dots is telling you what you already know.
    //
    // A fault is PAM being unable to answer at all: no `cosmos-lock` stack, a
    // module that failed to load. No colour can carry that — it is
    // indistinguishable from a wrong password, and the fix is in /etc/pam.d
    // rather than in your fingers — so it is the one thing still written out.
    property bool fault: false

    // One shake per rejection. The surface connects to this rather than
    // watching `message`, because two rejections in a row with the same reason
    // must still shake twice.
    signal rejected()

    function submit() {
        if (pam.active || root.authenticated || root.password === "")
            return;

        root.message = "";
        root.fault = false;

        if (!pam.start()) {
            root.password = "";
            root.message = "Authentication unavailable";
            root.fault = true;
            root.rejected();
        }
    }

    PamContext {
        id: pam

        config: "cosmos-lock"

        // PAM asks, we answer. The prompt text itself is ignored for the reason
        // `message` gives; an *error* mid-conversation (an expired account, a
        // failing module) is worth showing, because it explains a rejection the
        // password cannot fix.
        onPamMessage: {
            if (pam.responseRequired) {
                pam.respond(root.password);
                return;
            }

            if (pam.messageIsError && pam.message !== "") {
                root.message = pam.message;
                root.fault = true;
            }
        }

        onCompleted: result => {
            root.password = "";

            if (result === PamResult.Success) {
                root.message = "";
                root.fault = false;
                root.authenticated = true;
                return;
            }

            // MaxTries is PAM giving up on the stack rather than one wrong
            // password, and it is worth distinguishing: the field still works,
            // but this attempt never reached a comparison.
            // A verdict, not a fault: the field goes red and says nothing.
            root.message = result === PamResult.MaxTries
                ? "Too many attempts"
                : "Incorrect password";
            root.fault = false;

            root.rejected();
        }

        onError: error => {
            root.password = "";

            // PamError's own names ("StartFailed") belong in a log, not in
            // front of someone standing at a locked screen. StartFailed is the
            // one worth separating out: it means the stack named by `config`
            // could not be opened at all, which no password will fix and which
            // points at /etc/pam.d rather than at the user.
            root.message = error === PamError.StartFailed
                ? "Authentication unavailable"
                : "Authentication error";
            root.fault = true;

            root.rejected();
        }
    }
}
