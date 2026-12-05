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

  // ---- omni launcher -------------------------------------------------
  //
  // The launcher is a surface *inside* the island: the pill morphs into it and
  // back, so these are the metrics of that surface, not of a window.
  //
  // It stays deliberately small. The row cap is what keeps it from becoming a
  // panel: eight rows is enough to recognise what you are looking for without
  // the island growing into a list you have to read. Anything past eight
  // scrolls.
  readonly property int launcherRowHeight: 40
  readonly property int launcherMaxRows: 8
  readonly property int launcherRowSpacing: 2

  // The mode indicator is a circle in the launcher's top-left corner, and its
  // curve is concentric with the panel's: an inset of `launcherPadding` plus
  // its own radius comes to exactly launcherRadius, so the circle and the
  // corner share a centre and the gap between them is even all the way round.
  // Changing any of these three breaks that, so change them together.
  readonly property int launcherIndicatorSize: 24
  readonly property int launcherPadding: 8

  // The input row is exactly as tall as the indicator. Anything taller leaves
  // dead space above the circle and pushes it off the corner's centre.
  readonly property int launcherInputHeight: launcherIndicatorSize

  // A row's internals. These are shared rather than local to the row because
  // the view measures the rows to size the island (see LauncherView.rowsWidth)
  // and a measurement taken against different numbers than the layout uses is
  // a measurement that is wrong.
  readonly property int launcherRowInset: 8
  readonly property int launcherRowGap: 10
  readonly property int launcherIconSize: 24
  readonly property int launcherBadgeSize: 20
  // Gap between the input row and the result list
  readonly property int launcherListGap: 6

  // Width bounds. The launcher grows with its content between these, so a
  // short mode list is narrow and a long app name widens it — but only as far
  // as it has to. The maximum stays under IslandModule.maxWidth (640) so the
  // layer surface's own width never has to change.
  readonly property int launcherMinWidth: 380
  readonly property int launcherMaxWidth: 520

  // A panel corner rather than a capsule one, like the notification centre:
  // the launcher is tall enough that a capsule would read as an oval
  readonly property int launcherRadius: 20
  readonly property int launcherRowRadius: 12

  // The tallest the launcher can ever get, i.e. a full eight rows. The island
  // reserves this in its window height so typing — which changes the row count
  // on nearly every keystroke — morphs the pill inside room that was reserved
  // once, instead of resizing the Wayland surface per keystroke (DI-003).
  readonly property int launcherMaxHeight:
      launcherPadding * 2 + launcherInputHeight + launcherListGap
      + launcherMaxRows * launcherRowHeight
      + (launcherMaxRows - 1) * launcherRowSpacing

  // ---- icon menus ------------------------------------------------------
  //
  // The menu behind an icon in the applications view — a tray item's own
  // DBusMenu, or a pinned application's desktop actions — rendered as a
  // surface *inside* the island rather than as a popup window beside it.
  // Right-clicking an icon morphs the pill into it exactly as the launcher
  // does, so a menu is something the island shows and the island's back
  // gesture leaves, not a second window with its own lifetime and its own
  // idea of where the keyboard is.
  //
  // One set of metrics for both sources, because they are one surface: see
  // MenuView.
  //
  // Rows are shorter than the launcher's: a menu entry is one line of text,
  // with no sublabel to leave room for.
  readonly property int menuRowHeight: 30
  readonly property int menuMaxRows: 9
  readonly property int menuRowSpacing: 2

  // The header is the icon the menu was opened from, in a circle nested into
  // the panel's top-left corner on the same concentric reasoning as the mode
  // indicator: menuPadding plus half the circle comes to exactly
  // menuRadius, so circle and corner share a centre. Change the three
  // together or the gap around the circle stops being even.
  readonly property int menuIndicatorSize: 24
  readonly property int menuPadding: 8
  readonly property int menuRadius: 20

  // The header row is exactly as tall as its circle, for the same reason the
  // launcher's input row is
  readonly property int menuHeaderHeight: menuIndicatorSize
  readonly property int menuHeaderGap: 6

  // A row's internals. Shared rather than local to the delegate because the
  // view measures entry text against them to size the island, and a
  // measurement taken against different numbers than the layout uses is a
  // measurement that is wrong — same reasoning as the launcher's row metrics.
  readonly property int menuRowInset: 8
  readonly property int menuRowGap: 8
  readonly property int menuIconSize: 16
  readonly property int menuRowRadius: 10

  // A separator is a hairline with air either side of it, so it reads as a
  // division rather than as a disabled row
  readonly property int menuSeparatorHeight: 9

  // Width bounds, narrower than the launcher's: a menu is a list of short
  // commands, and one long entry should not stretch the island into a panel.
  // Still under IslandModule.maxWidth (640), so the layer surface's own width
  // never has to change.
  readonly property int menuMinWidth: 220
  readonly property int menuMaxWidth: 420

  // The tallest the menu can ever get, i.e. a full nine rows. Reserved in the
  // island's window height for the same reason the launcher's maximum is:
  // walking into a submenu changes the row count, and a reservation that
  // tracked the live height would resize the Wayland surface mid-morph
  // (DI-003).
  readonly property int menuMaxHeight:
      menuPadding * 2 + menuHeaderHeight + menuHeaderGap
      + menuMaxRows * menuRowHeight
      + (menuMaxRows - 1) * menuRowSpacing

  // ---- control centre --------------------------------------------------
  //
  // The quick settings panel: a surface inside the island like the launcher
  // and an icon's menu, entered by clicking the connectivity indicator.
  //
  // It is one vertical stack at a fixed content width — a 2x2 grid of
  // toggles, then the brightness, volume and microphone sliders.
  //
  // Each control carries its own dim surface (a capsule behind a tile, the
  // track behind a slider), and nothing groups them — which is why there are
  // no container metrics here. A box around the grid or around the sliders
  // would be a second outline inside the island's own.

  // Fixed, unlike the launcher's and the menu's bounds. Those grow with their
  // content because their content is text of unknown length; this panel's
  // content is a grid and three full-width sliders, and a width that moved
  // with the longest status line would wobble the island every time a device
  // name or an SSID changed underneath it.
  readonly property int controlWidth: 300
  readonly property int controlPadding: 12

  // A panel corner rather than a capsule one, like the launcher and the
  // notification centre, and the same radius — see IslandModule.panelCorner
  readonly property int controlRadius: 20

  // Between the toggle grid and the sliders. Larger than the gaps inside
  // either group, so the two read as two groups.
  readonly property int controlSectionGap: 10

  // A toggle tile: a round icon button, then the name with its status line
  // under it. The whole tile is the click target, not just the circle, so its
  // height is the row's height and not the circle's.
  //
  // The tile wears a *full* radius — a capsule — and its circle nests
  // concentrically into the rounded end, on the same reasoning as the
  // launcher's mode indicator and the menu's header circle. The circle is
  // centred vertically and inset from the left by the same `controlTileInset`,
  // so that inset plus half the circle comes to exactly half the tile's
  // height, which *is* the capsule's radius: circle and corner share a centre
  // and the gap around the circle is even all the way round.
  //
  // Which is why the inset is derived rather than written down. Changing the
  // height or the circle alone would break the concentricity silently; this
  // way the one number that has to follow does.
  readonly property int controlTileHeight: 48
  readonly property int controlTileIconSize: 34
  readonly property int controlTileInset:
      (controlTileHeight - controlTileIconSize) / 2
  readonly property int controlTileGap: 8
  readonly property int controlTileGlyphSize: 16
  readonly property int controlTileTextGap: 9

  // A slider is a bare pill. No label and no readout: the icon says which
  // slider it is and the fill says where it is, and a percentage next to a
  // filled bar is the same fact twice.
  readonly property int controlSliderHeight: 36
  readonly property int controlSliderSpacing: 8

  // The knob carries the icon and nothing else — it has no fill of its own, so
  // the only thing marking the position is the track fill ending underneath
  // it. These are still the knob's metrics because they are what the
  // value-to-position mapping measures against: the travel is the track minus
  // the knob, and the inset is what keeps the icon off the pill's rounded ends.
  readonly property int controlKnobInset: 3
  readonly property int controlKnobIconSize: 15

  readonly property int controlKnobSize: controlSliderHeight - controlKnobInset * 2

  // The toggle beside a slider: mute for the volume and microphone sliders,
  // night light beside brightness. A circle exactly as tall as the pill, so
  // the two read as one row rather than as a control with something stuck on
  // the end of it.
  readonly property int controlSideToggleSize: controlSliderHeight
  readonly property int controlSideToggleGlyphSize: 15
  readonly property int controlSideGap: 8

  // How far one wheel notch or one arrow key moves a slider
  readonly property real controlStep: 0.05

  // A slider's inline device list: the rows that expand *underneath* the
  // volume or microphone slider and push everything below them down.
  readonly property int controlMenuGap: 6
  readonly property int controlMenuRowHeight: 32
  readonly property int controlMenuRowSpacing: 2
  readonly property int controlMenuRowRadius: 10
  readonly property int controlMenuRowInset: 8
  readonly property int controlMenuRowGap: 9

  // The device glyph sits in a circle, like the tiles' icons, so a row reads
  // as belonging to the same panel as the controls above it
  readonly property int controlMenuIconSize: 22
  readonly property int controlMenuGlyphSize: 13

  // Rows shown at once. Past this the list scrolls rather than growing the
  // island, on the same reasoning as the launcher's and the menu's row caps —
  // and it is also what bounds the reservation below. A machine with a dock,
  // several HDMI outputs and a Bluetooth headset can publish a lot of sinks,
  // and an uncapped list would eventually make the panel taller than the
  // height the window reserved and resize the layer surface mid-morph.
  readonly property int controlMenuMaxRows: 6

  readonly property int controlMenuMaxHeight:
      controlMenuGap + controlMenuMaxRows * controlMenuRowHeight
      + (controlMenuMaxRows - 1) * controlMenuRowSpacing

  // The tallest the panel can ever get: both toggle rows, all three sliders,
  // and a full device list under one of them. Reserved in the island's window
  // height for the same reason the launcher's and the menu's maximums are —
  // opening a device list changes the height, and a reservation that tracked
  // the live one would resize the Wayland surface in the middle of the morph
  // (DI-003).
  readonly property int controlContentMaxHeight:
      controlTileHeight * 2 + controlTileGap
      + controlSectionGap
      + controlSliderHeight * 3 + controlSliderSpacing * 2
      + controlMenuMaxHeight

  readonly property int controlMaxHeight:
      controlContentMaxHeight + controlPadding * 2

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

  // Two more accents, added for the launcher: each of its six modes carries
  // its own, and the five above could not cover six modes without reusing
  // dangerColor for something that is not a danger.
  //
  // A mode's accent is worn by exactly one thing — the indicator circle beside
  // the launcher's input. Rows, selection, caret and text all stay monochrome,
  // so entering a mode recolours one 24px circle and nothing else. The accent
  // identifies the mode; it is not a theme.
  readonly property color tealColor: "#2dd4bf"
  readonly property color pinkColor: "#f472b6"
  readonly property color orangeColor: "#fb923c"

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

  // Terminal the launcher's shell mode opens a command in (Shift+Enter).
  // Matches the `terminal` in files/hyprland/hyprland.lua
  readonly property string terminal: "ghostty"

  // Unicode's emoji-test.txt, linked here from the `unicode-emoji` package by
  // modules/quickshell.nix. Absent until the system is rebuilt, which the
  // launcher's emoji mode says out loud rather than looking broken.
  readonly property string emojiDataPath:
      Quickshell.env("HOME") + "/.local/share/cosmos/emoji-test.txt"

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
