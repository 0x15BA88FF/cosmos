import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects

import "../config"
import "../services"

// One screen's worth of lock: a clock in the middle of the screen, and one row
// of pills along the bottom edge holding everything you can touch — who you
// are, which layout you are about to type in, the password, and power.
//
// A locked laptop is looked at far more often than it is unlocked, and the
// arrangement follows from that: the clock is the biggest thing on the screen
// and has the middle of it, while the machinery of logging in is a single
// strip at the edge that stays out of the way until it is wanted.
//
// It used to be the macOS login window's stack — an 86px monogram, the name
// under it, the field under that, all at mid-height, with the input source
// alone at the bottom. Four things down the centre of the screen is a lot of
// furniture for a surface whose job is mostly to show the time.
//
// Instantiated once per screen by `WlSessionLock`. Everything stateful it
// touches — the password buffer, the PAM conversation, the layout list — lives
// in `../services`, so a second screen is a second view and not a second
// session.
WlSessionLockSurface {
    id: root

    color: Theme.background

    // Any menu in the bar is open. The surface owns this rather than each pill
    // owning only its own, because two menus open at once would overlap each
    // other over the same few hundred pixels — opening one closes the other,
    // and that rule has to live where both are visible.
    readonly property bool menuOpen: picker.open || power.open

    function closeMenus() {
        picker.open = false;
        power.open = false;
        field.takeFocus();
    }

    // Ticks on the minute boundary rather than once a second: the clock shows
    // hours and minutes, and a lock screen is the last place that should keep a
    // timer waking the GPU sixty times a minute for a frame that is identical.
    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    // The ground under the wallpaper: what is on screen for the frame or two
    // before the image decodes, and the whole background if it never does. A
    // vertical lift rather than a flat fill, because the field and the avatar
    // sit on the lower half and a ground that darkens downward puts them
    // against the deepest part of it.
    Rectangle {
        anchors.fill: parent

        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.card }
            GradientStop { position: 1.0; color: Theme.background }
        }
    }

    // The desktop's own wallpaper. Loaded asynchronously on purpose: a lock
    // surface that blocks on decoding a few megabytes of JPEG is a lock that
    // appears late, and the ground above is already covering the screen while
    // it works.
    Image {
        id: picture

        anchors.fill: parent

        source: Wallpaper.source
        fillMode: Image.PreserveAspectCrop
        cache: false
        asynchronous: true

        // Drawn by the effect below rather than directly, which is what
        // `MultiEffect` wants of its source
        visible: false
    }

    MultiEffect {
        anchors.fill: parent

        source: picture
        blurEnabled: true
        blur: Theme.wallpaperBlur
        blurMax: Theme.wallpaperBlurMax
        brightness: Theme.wallpaperBrightness
        saturation: Theme.wallpaperSaturation

        // Faded in rather than switched on, so a wallpaper that decodes a beat
        // after the surface appears arrives as the screen settling instead of
        // as a flash
        opacity: picture.status === Image.Ready ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationStandard
                easing.type: Theme.easingStandard
            }
        }
    }

    // Everything above this line is the picture; everything below it is the
    // lock. The scrim is what keeps the second legible over the first.
    Rectangle {
        anchors.fill: parent

        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.scrimTop }
            GradientStop { position: 1.0; color: Theme.scrimBottom }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter

        y: Math.round(root.height * Theme.clockPosition)
        spacing: Theme.clockSpacing

        Text {
            anchors.horizontalCenter: parent.horizontalCenter

            // Twelve-hour, matching the island's own clock indicator, but
            // without the meridiem it shows: at 88px the hour is unmistakable
            // from context, and "PM" hung off a numeral this size is a second
            // typographic weight carrying no information.
            //
            // Built by hand because Qt cannot express it. `Qt.formatDateTime`
            // reads `h` as twelve-hour *only* when the format also contains
            // AP/ap — "h:mm" alone silently gives 24-hour, which is what this
            // line did on its first run.
            text: {
                const hour = clock.date.getHours() % 12;
                return (hour === 0 ? 12 : hour)
                    + Qt.formatDateTime(clock.date, ":mm");
            }
            font.pixelSize: Theme.clockSize
            font.weight: Font.DemiBold
            // Negative tracking, because digits at display size set loose:
            // without it the colon floats and the two halves read as separate
            // numbers rather than as a time.
            font.letterSpacing: -2
            color: Theme.foreground
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter

            // No year, unlike the island's indicator: the one thing nobody
            // looking at a locked screen is unsure of is which year it is
            text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
            font.pixelSize: Theme.dateSize
            font.weight: Font.Medium
            color: Theme.mutedForeground
        }
    }

    // The bar. Read left to right it is who, how, what, and then the way out:
    // the account is a fact, the layout is a thing to check, the field is what
    // the hands came for, and power is the action that is not logging in.
    //
    // Centred as a block and sized by its contents, so the field keeps the
    // optical middle of the screen while the pills either side of it grow with
    // a long username or a layout named "English (US)".
    Row {
        id: bar

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.barMargin

        spacing: Theme.barGap

        // The menus overflow upward out of their pills and out of this Row.
        // Nothing clips between here and the surface, so they are free to; the
        // z-order below is what puts them over the hint line they cross.
        z: 2

        AccountPill {}

        InputSourcePicker {
            id: picker

            onOpenChanged: if (picker.open)
                power.open = false
        }

        PasswordField {
            id: field

            anchors.verticalCenter: parent.verticalCenter
        }

        PowerMenu {
            id: power

            onOpenChanged: if (power.open)
                picker.open = false
        }
    }

    // Above the bar rather than inside it, so that a rejection appearing — and
    // "Verifying…" appearing and going — never moves the field the user is
    // typing into, and never changes the bar's width mid-password.
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bar.top
        anchors.bottomMargin: Theme.hintSpacing

        // **Faults only.** "Verifying…" and "Incorrect password" used to
        // appear here; both are now the field's own border — a wait is a
        // pulse and a refusal is red, and neither needed a sentence under
        // the bar restating what the field was already doing.
        //
        // What is left is the case no colour can carry: PAM unable to answer
        // at all. A red border for "there is no cosmos-lock stack" is
        // indistinguishable from a red border for a typo, and the two want
        // very different things from you.
        text: Auth.fault ? Auth.message : ""
        font.pixelSize: Theme.hintSize
        color: Theme.destructive

        opacity: text !== "" ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationQuick
                easing.type: Theme.easingStandard
            }
        }
    }

    // Closes an open menu by clicking off it. There is nothing else on this
    // screen to click, so the whole surface can be the dismissal target — and
    // the keyboard goes straight back to the field, which is where every click
    // on this screen ultimately wants it.
    //
    // Under the bar in z and above everything else, which is the arrangement
    // that makes a click on a menu row reach the row and a click anywhere else
    // close the menu.
    MouseArea {
        anchors.fill: parent

        visible: root.menuOpen
        z: 1

        onClicked: root.closeMenus()
    }

    // The field is the only thing on the surface that wants the keyboard, and
    // the protocol has already given the keyboard to the surface — so this is
    // the whole of focus handling. Re-taken on `visible` for a screen that
    // arrives after the lock did (a monitor plugged in while locked).
    Component.onCompleted: field.takeFocus()

    onVisibleChanged: if (root.visible)
        field.takeFocus()

    // Escape is the keyboard's way out of a menu the pointer opened. It arrives
    // at the field because the field never gave the keyboard up — see
    // PasswordField.escaped.
    Connections {
        target: field

        function onEscaped() {
            if (root.menuOpen)
                root.closeMenus();
        }
    }
}
