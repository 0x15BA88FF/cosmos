import QtQuick

import "../config"
import "../services"

// The password pill: dots, a placeholder, a Caps Lock lamp, and a flinch when
// PAM says no.
//
// The one pill in the bottom bar that is not a `BarPill`, and deliberately: its
// fill follows keyboard focus rather than the pointer, it is the only one with
// a width of its own, and it carries the refusal shake. It takes `barHeight`
// from the same place the others do, which is the part that has to agree.
//
// It owns no password state. `Auth` is the buffer, and this is a view onto it
// bound one way in (`text`) and one way out (`onTextEdited`) — which is what
// makes a second copy of this on a second screen harmless rather than a loop.
Item {
    id: root

    implicitWidth: Theme.fieldWidth
    implicitHeight: Theme.barHeight

    function takeFocus() {
        input.forceActiveFocus();
    }

    // Refused, and not yet retyped.
    //
    // Held rather than derived from `Auth.message`, because the message
    // outlives the moment: it stays set until the next submit, so a border
    // bound to it would stay red while you typed the correct password. This
    // clears on the first keystroke, which is the gesture that means "I know,
    // I am trying again".
    property bool refused: false

    // Escape, forwarded. The field holds the keyboard whenever a menu in the
    // bar is open — the menus are opened by the pointer and never take focus —
    // so a key pressed to dismiss one arrives here and nowhere else.
    signal escaped()

    Rectangle {
        id: pill

        anchors.fill: parent

        // Shaken rather than the whole account block: the field is what was
        // wrong, and a name and an avatar that move with it read as the screen
        // glitching instead of as an answer being refused.
        transform: Translate { id: shake }

        radius: height / 2

        // A surface like the pills beside it.
        color: Theme.card

        // ---- the field is the status readout ------------------------
        //
        // Refused is red, focused is the ring, otherwise the hairline. There
        // used to be a line of text under the bar saying "Incorrect
        // password" — which is a sentence telling you what the dots already
        // told you — and "Verifying…", which is a sentence that appears and
        // vanishes under the thing you are looking at. The border is where
        // the eye already is.
        //
        // Verifying is the pulse below rather than a fourth colour: a wait
        // is not a *state* of the field so much as something happening to
        // it, and a still colour cannot say "still going".
        border.width: 1
        border.color: root.refused ? Theme.destructive
            : input.activeFocus ? Theme.ring : Theme.border

        // Dimmed while PAM is thinking. pam_unix sits on a wrong password for a
        // second or two before answering, and a field that looks live through
        // that delay invites a second go at typing into it.
        opacity: Auth.busy ? 0.75 : 1

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationQuick
                easing.type: Theme.easingStandard
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Theme.durationQuick
                easing.type: Theme.easingStandard
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationQuick
                easing.type: Theme.easingStandard
            }
        }

        // Verifying: a ring that breathes over the border.
        //
        // An overlay rather than an animated `border.color`, for the reason
        // the theme swatch is drawn the same way — a colour that is both
        // bound to state *and* animated by a loop is two things driving one
        // property, and the loop wins until it is stopped, leaving whatever
        // value it stopped on. Opacity on a second rectangle has no such
        // argument with the first.
        Rectangle {
            id: working

            anchors.fill: parent
            radius: parent.radius

            color: "transparent"
            border.width: 1
            border.color: Theme.ring

            opacity: 0
            visible: opacity > 0

            SequentialAnimation on opacity {
                running: Auth.busy
                loops: Animation.Infinite
                alwaysRunToEnd: true

                NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 420; easing.type: Easing.InOutSine }
            }
        }

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: Theme.fieldInset
            // Room on the right for the lamp, kept reserved whether or not it
            // is lit, so turning Caps Lock on mid-password does not reflow what
            // has already been typed
            anchors.rightMargin: Theme.fieldInset + Theme.fieldTextSize

            font.pixelSize: Theme.fieldTextSize
            color: Theme.foreground
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            clip: true

            // Dots from the first keystroke, unlike the island's Wi-Fi key
            // field: that one shows each character briefly because a WPA key is
            // long and copied off a label, while this is a password its owner
            // knows by muscle memory and is typing in front of whoever is
            // standing there.
            echoMode: TextInput.Password
            passwordCharacter: "•"

            // One way in, one way out. `onTextEdited` fires only for edits the
            // user made, so writing back to Auth here cannot re-enter through
            // the `text` binding — and the binding survives, which is what lets
            // Auth clear the field on a verdict.
            text: Auth.password
            onTextEdited: {
                Auth.password = input.text;

                // Typing again is the gesture that retires the refusal
                root.refused = false;
            }

            readOnly: Auth.busy

            selectByMouse: false

            // The field is centre-aligned, so an empty one puts the caret in
            // the middle of the placeholder and blinks through the word
            // "Password". There is nowhere else for it to be until there is
            // text, and nothing to point at either.
            cursorVisible: input.activeFocus && input.text !== ""

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    Auth.submit();
                    event.accepted = true;
                    return;
                }

                if (event.key === Qt.Key_Escape) {
                    root.escaped();
                    event.accepted = true;
                }
            }

            Text {
                anchors.fill: parent

                visible: input.text === ""
                text: "Enter Password"
                font.pixelSize: Theme.fieldTextSize
                color: Qt.alpha(Theme.foreground, 0.4)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        // The Caps Lock lamp. The one authentication failure a dotted field
        // gives no clue about, so it is called out on the field itself rather
        // than left to the hint line, which only speaks after a rejection.
        Text {
            anchors.right: parent.right
            anchors.rightMargin: Theme.fieldInset
            anchors.verticalCenter: parent.verticalCenter

            visible: opacity > 0
            opacity: Keyboard.capsLock ? 1 : 0

            text: "⇪"
            font.pixelSize: Theme.fieldTextSize
            color: Theme.foreground

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durationSmooth
                    easing.type: Theme.easingStandard
                }
            }
        }
    }

    // Three out-and-backs, decaying, on the pill's own translation. Decaying
    // rather than even, because a shake that ends as abruptly as it started
    // reads as the field having moved rather than as it having refused.
    SequentialAnimation {
        id: refusal

        NumberAnimation {
            target: shake
            property: "x"
            to: -Theme.shakeDistance
            duration: Theme.durationShake
            easing.type: Easing.OutSine
        }
        NumberAnimation {
            target: shake
            property: "x"
            to: Theme.shakeDistance
            duration: Theme.durationShake * 2
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: shake
            property: "x"
            to: -Theme.shakeDistance * 0.6
            duration: Theme.durationShake * 2
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: shake
            property: "x"
            to: Theme.shakeDistance * 0.3
            duration: Theme.durationShake * 2
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: shake
            property: "x"
            to: 0
            duration: Theme.durationShake * 2
            easing.type: Easing.OutSine
        }
    }

    Connections {
        target: Auth

        // On the signal rather than on the message, so two rejections for the
        // same reason still shake twice
        function onRejected() {
            // A fault is not a refusal of *this password* — the field has no
            // opinion to express about it, and LockSurface writes it out
            // instead. Shaking and reddening for "there is no PAM stack"
            // would be the field blaming the typing.
            root.refused = !Auth.fault;

            refusal.restart();
            input.forceActiveFocus();
        }
    }
}
