pragma Singleton

import Quickshell
import QtQuick

Singleton {
  readonly property string wallpaperPath: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers/the-architects-dream.jpg"

  // The notch: the teaser the island shows while the cursor is on the top
  // edge, before it is opened. Hovering reveals it; clicking it opens the
  // island properly.
  //
  // Only the height lives here. The width is derived from the default view, so
  // the notch is exactly as wide as the island it opens into and the two stay
  // matched if that view's contents change — see IslandModule.closedWidth.
  readonly property int notchHeight: 9

  readonly property int outerGap: 8
  readonly property int cornerRadius: 18

  // ---- animation vocabulary ------------------------------------------
  //
  // Named by what the motion *means*, not by how long it happens to be, so
  // "is this consistent?" is a checkable property rather than a judgement.
  // Before these existed the island had 14 distinct hard-coded durations and
  // 24 animations with no easing at all (silently Linear), with the same
  // semantic motion timed differently in different files (DI-002).
  //
  // Rule: every animation names a duration token and an easing token. No
  // literals, and never rely on the default easing.

  // Audio-rate motion: the media card's spectrum bars track the stream, so
  // they must not lag behind it
  readonly property int durationReactive: 80

  // Press feedback — a button shrinking under the cursor
  readonly property int durationInstant: 120

  // Hover tints and other small state changes
  readonly property int durationQuick: 150

  // Opacity fades, icon rotation, submenu width changes
  readonly property int durationSmooth: 200

  // Panel morphs and view transitions: the island's own motion. Everything
  // that moves together moves on this.
  readonly property int durationStandard: 250

  // One-shot reveal sweeps: gauges and rings filling from empty when a view
  // opens
  readonly property int durationReveal: 600

  // One half-cycle of a looping pulse (a glow breathing, an unread badge)
  readonly property int durationPulse: 600

  // Artwork rotation on the expanded media card
  readonly property int durationAmbient: 7000

  // The notification centre's close morph hands the pill's corner radius back
  // only *after* the panel has all but finished shrinking. These two partition
  // durationStandard: the pill spends durationCornerHold getting smaller while
  // still wearing the panel's flat corner, then durationCornerRelease easing
  // that corner back to the capsule — by which point the size change left is
  // small enough that the two radii already agree within a pixel or two, so
  // the hand-off is invisible.
  //
  // Animating the corner *with* the size is what made the pill read as a
  // circle on the way out: a capsule's radius is half its height, so the
  // instant the centre closed the radius jumped from notificationRadius to
  // half of 660 and the panel rounded itself into an oval on its way down
  // instead of simply shrinking into the island.
  readonly property int durationCornerHold: 180
  readonly property int durationCornerRelease: 70

  readonly property int easingStandard: Easing.OutCubic
  readonly property int easingPulse: Easing.InOutSine

  // Which way scrolling cycles the island's views — separately per device so
  // one can be flipped without affecting the other:
  //
  //   input:natural_scroll          = false   (mouse wheel)
  //   input:touchpad:natural_scroll = true    (touchpad)
  //
  // The compositor applies each device's setting before the event reaches us,
  // so the event sign already follows the scroll direction: negative is down
  // on both a conventional wheel and a natural-scroll touchpad. The island's
  // base mapping therefore suits both, and inverting the touchpad on top of
  // its natural scrolling would reverse it. These flags are only an escape
  // hatch for a device that still feels backwards; keep them false for the
  // normal settings above. `quickshell ipc call island scrollInvert <bool>`
  // and `scrollInvertTouchpad <bool>` flip them at runtime for testing.
  readonly property bool scrollInvertCycle: false
  readonly property bool scrollInvertCycleTouchpad: false

  // The island's animation duration; its reset-on-hide timer waits for it.
  // Retained as the name the island's own transitions are written against;
  // identical to durationStandard.
  readonly property int animationDuration: durationStandard

  // crossfade duration for wallpaper changes
  readonly property int wallpaperCrossfadeDuration: 500

  // Width of a floating toast card. The toasts are bare cards over the
  // desktop, so this is the card's own width — not the width of something
  // around it. (It was 388 while the pill morphed into the toast stack, with
  // notificationPadding inset on each side; 364 keeps the cards the size they
  // already were now that the pill is out of the picture.)
  readonly property int notificationToastWidth: 364
  // Width the pill morphs to for the notification centre. Fixed, so the morph
  // has a stable target.
  readonly property int notificationPanelWidth: 428
  // Nearly full-height, so the centre shows as many notifications as it can.
  //
  // The ceiling is the screen: the island window reserves
  // outerGap + this + shadowRoom (8 + 660 + 40 = 708 on a 768px display) and
  // is clamped to the screen height, so a value too large for the display
  // would be silently cut off rather than scaling. The toast and alert stacks
  // also hang below the panel, and at this height there is only room for about
  // one card before it would run off the bottom — IslandModule clamps both so
  // they stay on screen.
  readonly property int notificationPanelHeight: 660
  readonly property int notificationPadding: 12
  readonly property int notificationCardSpacing: 8
  // Rounded corners for the morphed notification surface: a touch more than
  // the bare card radius so the pill's outline reads rounder, matching the
  // rounded quadrant of the pill's own circle in the compact views
  readonly property int notificationRadius: 20
  readonly property int notificationCardRadius: 12
  // A notification's attached preview image, rounded a little less than the
  // card it sits inside so the nesting reads as nesting. (The app icon tile
  // needs no equivalent: its icon is inset far enough from its own rounded
  // background that the two corners never meet.)
  readonly property int notificationImageRadius: 8

  // How many arriving cards the pill stacks at once
  readonly property int notificationMaxToasts: 3

  // Fallback lifetime for a toast whose sender asked for no timeout, and the
  // shorter life a low-priority card gets when the sender left it open
  readonly property int notificationToastDuration: 5000
  readonly property int notificationLowToastDuration: 3000

  readonly property color backgroundColor: "#000"
  readonly property color foregroundColor: "#fff"

  readonly property color dangerColor: "#ef4444"

  readonly property color greenColor: "#22c55e"
  readonly property color amberColor: "#ffb454"
  readonly property color blueColor: "#5b6cff"

  // Volume OSD accent: the speaker icon and the bar's fill
  readonly property color purpleColor: "#8b7cf7"

  // Battery alert thresholds as fractions of full charge
  readonly property real batteryLowLevel: 0.20
  readonly property real batteryCriticalLevel: 0.10

  // Charge-limit alert level; the alert fires once per charge session
  // when the level reaches it on AC. 0 (or 1) disables it
  readonly property real chargeLimit: 0.80

  // Bluetooth peripheral battery warning, as a fraction of full charge.
  // Headphones and mice report their level over BlueZ; 20% matches the
  // laptop battery's low threshold
  readonly property real bluetoothLowLevel: 0.20

  readonly property int frameBorder: 4
  readonly property color frameColor: "#000"

  // Pinned applications for the applications view, as desktop entry ids
  readonly property var pins: [
    "com.mitchellh.ghostty",
    "helium",
    "org.gnome.Nautilus",
    "obsidian",
    "zotero",
  ]

  // pins resolved against the desktop entry database; ids that no longer
  // match an entry are dropped
  readonly property var pinnedApps: pins
      .map(id => DesktopEntries.applications.values.find(app => app.id === id))
      .filter(Boolean)
}
