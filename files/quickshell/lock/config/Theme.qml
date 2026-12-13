pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The lock's own vocabulary: a dozen numbers and six colours.
//
// Deliberately *not* an import of the island's `config/Config.qml`. A separate
// Quickshell configuration cannot reach into another one's tree without a
// relative import that breaks the moment either moves, and Config is a
// thousand lines of island metrics the lock has no use for. Restating the few
// values a single screen needs is the cheaper of the two couplings — and the
// ones that carry the look across (the near-black ground, white text, OutCubic)
// are the same values Config holds.
Singleton {
    id: root

    // ---- colour -----------------------------------------------------------
    //
    // **The island's colours, read from disk.**
    //
    // The lock is a separate Quickshell configuration and cannot import the
    // island's — `import "../default/config"` logs `Module path … is outside
    // of the config folder` and every lookup comes back `undefined`. A
    // symlinked singleton *is* followed, but a relative link across the two
    // trees only survives `my.liveFilesRoot`; installed, each configuration is
    // its own store path and `../../shared` escapes it.
    //
    // So the island publishes instead. `ThemeService` writes its resolved
    // tokens to `~/.local/state/cosmos/theme.json` on every theme change, and
    // this reads them. Nothing is shared, nothing can drift out of step, and
    // the lock follows a theme whose colours were *computed* just as happily
    // as one whose colours were written down.
    //
    // The fallbacks below are the Dark theme, which is what a first boot, a
    // deleted state directory or a half-written file gets. They are the only
    // colours this tree still states, and they exist so the lock can always
    // come up — a lock that refuses to render is a lock you cannot get past.
    FileView {
        id: published

        path: Quickshell.env("HOME") + "/.local/state/cosmos/theme.json"

        // Synchronous: the surface is built from these on the first frame, and
        // an async read would paint the fallbacks and then flick to the theme.
        blockLoading: true

        // The island owns this file. The lock is up for seconds at a time and
        // the theme cannot change underneath it.
        watchChanges: false

        // Absent on a first run, which is ordinary and not an error
        printErrors: false
    }

    readonly property var tokens: {
        const raw = String(published.text() ?? "").trim();
        if (raw === "")
            return ({});

        try {
            const saved = JSON.parse(raw);
            return saved.tokens ?? ({});
        } catch (e) {
            // Truncated or hand-edited. The fallbacks are a fine answer and a
            // lock that refuses to draw is not.
            return ({});
        }
    }

    function token(name: string, fallback: string): color {
        return root.tokens[name] ?? fallback;
    }

    readonly property color background: root.token("background", "#09090b")
    readonly property color foreground: root.token("foreground", "#fafafa")

    // What the bar's pills and the password field are made of: a real
    // surface, dark enough to carry its text over any wallpaper.
    readonly property color card: root.token("card", "#18181b")

    // The menus, which sit above the bar over the same photograph
    readonly property color popover: root.token("popover", "#18181b")

    // Secondary text: the date, the fault line under the bar, the layout name
    readonly property color mutedForeground: root.token("mutedForeground", "#a1a1aa")

    // Hover, and the refused state of the password field
    readonly property color accent: root.token("accent", "#27272a")
    readonly property color destructive: root.token("destructive", "#ef4444")

    // The hairline around a pill, and where keyboard focus lands
    readonly property color border: root.token("border", "#27272a")
    readonly property color ring: root.token("ring", "#d4d4d8")

    // ---- the wallpaper ---------------------------------------------------
    //
    // Blurred hard and darkened, which is not decoration: the clock is white
    // text at 88px, and it has to stay legible over whatever photograph
    // happens to be the wallpaper. A sharp image would make that a matter of
    // luck.
    //
    // The bar no longer depends on any of this — its pills bring their own
    // ground now — but the clock still does.
    readonly property real wallpaperBlur: 1.0
    readonly property int wallpaperBlurMax: 64

    // Knocked down and desaturated at the source, *before* the scrim gets to
    // it. A scrim alone cannot be tuned for this: its opacity has to be set
    // for the brightest wallpaper in the directory or the text washes out on
    // that one, and set that high it buries the dark ones. Taking brightness
    // off the image first narrows the range the scrim has to cover, so one
    // setting works for a night sky and for a bright painting alike —
    // measured against Saint-Cloud.jpg, which is the worst case here.
    readonly property real wallpaperBrightness: -0.28
    readonly property real wallpaperSaturation: -0.15

    // The wash between the photograph and the lock. Darker at the bottom,
    // where the bar sits; lighter at the top, so the picture is still
    // recognisably itself behind the clock. The one pair here that is
    // legitimately translucent — a scrim with no alpha is a wall.
    readonly property color scrimTop: Qt.rgba(0, 0, 0, 0.45)
    readonly property color scrimBottom: Qt.rgba(0, 0, 0, 0.72)

    // ---- motion ----------------------------------------------------------
    //
    // Same three-step vocabulary the island uses, under the same names, so a
    // value moved between the two trees still means what it meant.
    readonly property int durationInstant: 120
    readonly property int durationQuick: 150
    readonly property int durationSmooth: 200
    readonly property int durationStandard: 250

    readonly property int easingStandard: Easing.OutCubic

    // One shake of the field when PAM says no: three of these out and back is
    // the whole gesture, so it has to be short enough that the sum still reads
    // as a flinch rather than as an animation
    readonly property int durationShake: 55
    readonly property int shakeDistance: 9

    // ---- the clock -------------------------------------------------------
    //
    // Big and the first thing on the screen — the lock is a clock you can also
    // log in through. A fraction of the height rather than a fixed inset so it
    // sits in the same place on the laptop panel and on an external display.
    //
    // 0.38 and not the 0.13 it was: the account block used to sit under it at
    // mid-height, and with everything moved to the bottom bar a clock left up
    // at 13% had the whole middle of the screen empty below it. This is the
    // optical centre rather than 0.5 — a block centred on the geometric middle
    // reads as sitting low once there is a bar along the bottom edge.
    readonly property real clockPosition: 0.38
    readonly property int clockSize: 88
    readonly property int clockSpacing: 2
    readonly property int dateSize: 17

    // ---- the bottom bar --------------------------------------------------
    //
    // Everything you can touch, in one row along the bottom edge: who you are,
    // which layout you are about to type in, the password, and the power
    // button. There used to be an 86px avatar and a name stacked above the
    // field at mid-height; the bar replaced all of it.
    //
    // One height for all four pills, because a row of capsules that differ by
    // two pixels reads as a row that failed to line up. The password field is
    // the only one with a width of its own — the rest take theirs from what is
    // inside them.
    readonly property int barHeight: 34
    readonly property int barGap: 8
    readonly property int barMargin: 40
    readonly property int barInset: 12

    // Between a pill's icon and its label, and the size of the icon itself.
    // 15 against 13px text: an icon set on the same grid as the cap height
    // reads as smaller than the text beside it, so it is given a little more.
    readonly property int barGlyphGap: 7
    readonly property int barIconSize: 15
    readonly property int barTextSize: 13

    readonly property int fieldWidth: 232
    readonly property int fieldInset: 12
    readonly property int fieldTextSize: 13
    readonly property int hintSize: 12
    readonly property int hintSpacing: 10

    // ---- the menus a bar pill opens --------------------------------------
    //
    // The input sources and the power actions. Both drop upward, because the
    // bar is at the bottom edge and a list below it would be off the display.
    //
    // `barMenuPadding` is not decoration: `clip` on a Rectangle clips to the
    // bounding box and not to the rounded shape, so a row highlight that
    // reached the surface's edge would square off the corner it was supposed
    // to be inside. Insetting the rows by a few pixels is what keeps the
    // corners round, and it is why the highlights carry a radius of their own.
    readonly property int barMenuGap: 8
    readonly property int barMenuRadius: 12
    readonly property int barMenuPadding: 4
    readonly property int barMenuRowHeight: 32
    readonly property int barMenuRowRadius: 8
    readonly property int barMenuInset: 10
}
