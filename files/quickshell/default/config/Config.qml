pragma Singleton

import Quickshell
import QtQuick

Singleton {
  // Where the launcher's wallpaper mode looks for choices
  readonly property string wallpaperDirectory:
      Quickshell.env("HOME") + "/Pictures/Wallpapers"

  // The wallpaper this shell comes up with before one has ever been picked.
  // Not the answer to "which wallpaper is up" — that is
  // WallpaperService.effective, which falls back to this.
  readonly property string wallpaperPath:
      "file://" + wallpaperDirectory + "/the-architects-dream.jpg"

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

  // ---- what one scroll step costs ---------------------------------------
  //
  // A wheel notch is a discrete event and a touchpad swipe is not: the
  // compositor reports high-resolution scrolling as a stream of small pixel
  // deltas, dozens of them for one finger movement. Anything that acts once
  // per wheel event therefore behaves completely differently on the two
  // devices — one notch paged the control centre's grid by one, and one
  // two-finger swipe paged it to the far end and back before the fingers
  // left the pad.
  //
  // So a discrete scroller measures *travel* instead of counting events:
  // `WheelStepper` accumulates the deltas and emits one step per
  // `scrollStepPixels` of touchpad travel (or per notch on a wheel, where a
  // notch is already one step). These are the two sizes a step comes in.
  //
  // Sized against this machine's touchpad, which the compositor scales by
  // `input:touchpad:scroll_factor = 0.7` before the shell ever sees it: one
  // comfortable two-finger swipe is a couple of hundred pixels of travel. So
  // a list steps a handful of rows per swipe and the grid turns a page or
  // two, and a flick is one of either — which is what the gesture looks like
  // it should do.
  readonly property int scrollStepPixels: 40

  // Turning a whole page of settings is a bigger move than stepping a list by
  // one row, so it asks for more travel: the three pages of tiles must not be
  // crossable by accident while reaching for the sliders below them.
  readonly property int scrollPageStepPixels: 100

  // How long a gesture has to go quiet before it is over. A part-finished
  // step is then rounded rather than dropped — past half a step's travel it
  // becomes one step, below that it is forgotten.
  //
  // Both halves matter. Carrying the remainder into the next gesture would
  // make the next swipe step early, which reads as the scroll being
  // inconsistent rather than as arithmetic; dropping it outright would make a
  // small flick do nothing at all, which is the other way to feel broken.
  readonly property int scrollSettleDelay: 180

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

  // A row's internals. Here rather than local to the row because the row is
  // not the only thing that lays out against them — the clipboard thumbnail
  // and the remove button both sit in slots sized from these.
  readonly property int launcherRowInset: 8
  readonly property int launcherRowGap: 10
  readonly property int launcherIconSize: 24
  readonly property int launcherBadgeSize: 20
  // Gap between the input row and the result list
  readonly property int launcherListGap: 6

  // One fixed width, for every mode and for the mode list itself.
  //
  // The launcher used to grow with its content between a minimum and a
  // maximum, which meant the panel changed shape whenever the longest row
  // changed — entering a mode resized it, and so did a query narrowing to a
  // shorter app name. Pinned instead to what the mode list already measured
  // out to, so the surface a mode is entered *from* is the surface it is
  // entered *into*, and nothing moves sideways while you type. Rows elide,
  // which is what makes one width affordable for all of them.
  //
  // Stays under IslandModule.maxWidth (640) so the layer surface's own width
  // never has to change.
  readonly property int launcherWidth: 380

  // A panel corner rather than a capsule one, like the notification centre:
  // the launcher is tall enough that a capsule would read as an oval
  readonly property int launcherRadius: 20
  readonly property int launcherRowRadius: 12

  // Corner on a clipboard thumbnail, drawn inside the row's icon slot. Tighter
  // than the row's own curve for the reason the notification preview's is
  // tighter than its card's: the nesting should read as nesting.
  readonly property int launcherThumbnailRadius: 4

  // The emoji mode's grid.
  //
  // Emoji are the one mode that is not a list, because an emoji *is* its own
  // label: a name and a keyword line beside it is three lines of text to read
  // before recognising the thing you were already looking at, and eight at a
  // time to pick one of nineteen hundred. Cells are square and derived from
  // the launcher's width, so the grid fills it exactly whatever the column
  // count — eight of them over `launcherWidth` lands near 45px, which fits a
  // 26px glyph with room to show selection around it.
  //
  // Six lines rather than the list's eight, because a line here is 45px and
  // not 40: six keeps the grid inside `launcherMaxHeight`, which is the
  // reserved window height and must not have to grow for one mode.
  readonly property int launcherEmojiColumns: 8
  readonly property int launcherEmojiRows: 6
  readonly property int launcherEmojiSize: 26
  readonly property int launcherEmojiRadius: 10

  // The wallpaper mode's grid. A grid rather than a list for the reason the
  // emoji one is: the picture *is* the label, and nobody recognises a
  // wallpaper by its filename. At `launcherWidth` like every other mode — the
  // launcher is one shape.
  //
  // Three across, nine on screen, and 16:9 because that is the shape of the
  // thing being chosen: a square thumbnail of a wide picture is a crop, and a
  // crop is not what ends up on screen. Three lines of 68px keeps it well
  // inside `launcherMaxHeight`.
  readonly property int launcherWallpaperColumns: 3
  readonly property int launcherWallpaperRows: 3
  readonly property real launcherWallpaperAspect: 16 / 9
  readonly property int launcherWallpaperRadius: 10

  // Breathing room between tiles. The emoji grid has none — its cells are
  // selection beds around a glyph and gaps would read as misalignment — but a
  // tile is a picture with an edge, and pictures that touch read as one
  // picture.
  readonly property int launcherTileGap: 6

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

  // A fixed width, narrower than the launcher's: a menu is a list of short
  // commands, and long text elides rather than stretching the island into a
  // panel. Still under IslandModule.maxWidth (640), so the layer surface's own
  // width never has to change.
  readonly property int menuWidth: 200

  // The tallest the menu can ever get, i.e. a full nine rows. Reserved in the
  // island's window height for the same reason the launcher's maximum is:
  // walking into a submenu changes the row count, and a reservation that
  // tracked the live height would resize the Wayland surface mid-morph
  // (DI-003).
  readonly property int menuMaxHeight:
      menuPadding * 2 + menuHeaderHeight + menuHeaderGap
      + menuMaxRows * menuRowHeight
      + (menuMaxRows - 1) * menuRowSpacing

  // ---- the clock panel ---------------------------------------------------
  //
  // The surface the island morphs into when the clock in its default view is
  // clicked: one view at a time — calendar, pomodoro, timer, world clocks,
  // alarms — with a slim column of dots on the right edge saying which.
  //
  // **Every view is exactly `clockPageHeight` tall.** That is the panel's one
  // hard rule: the island must not resize while a scroll gesture moves between
  // views, so a page that wants more room elides or scrolls inside itself
  // rather than growing the pill (the alarms list does exactly that). The pill
  // morphs once on the way in and once on the way out, and never in between.
  readonly property int clockWidth: 320
  readonly property int clockPadding: 12

  // A panel corner rather than a capsule one, and the same radius the
  // launcher, the icon menu and the control centre use — see
  // IslandModule.panelCorner.
  readonly property int clockRadius: 20

  // The pager's own width: the panel minus the dot column it sits beside.
  readonly property int clockDotColumnWidth: 16
  readonly property int clockPageWidth: clockWidth - clockDotColumnWidth

  // Derived from the calendar, which is the one page whose height is not a
  // choice: a header, the weekday letters and six rows of cells (see
  // clockCalendarRows). Every other page is laid out to fit this.
  readonly property int clockPageHeight: clockHeaderHeight + clockHeaderGap
      + clockWeekdayHeight + clockCalendarRows * clockCellHeight

  readonly property int clockHeaderHeight: 24
  readonly property int clockHeaderGap: 8

  // The position dots: a column on the trailing edge, the current one drawn as
  // a capsule rather than a bigger circle — a dot that grows moves its
  // neighbours, and one that lengthens does not. Clickable, unlike the control
  // centre's page dots, because five views is a set you aim at rather than a
  // position readout.
  readonly property int clockDotSize: 5
  readonly property int clockDotActiveLength: 12
  readonly property int clockDotSpacing: 6
  readonly property int clockDotHitSize: 16

  // ---- the calendar ------------------------------------------------------
  //
  // Always six rows, whatever the month needs. February on a Monday fits in
  // four and a 31-day month starting on Sunday needs six, so a grid that sized
  // itself would change the panel's height depending on the month — which is
  // the one thing this panel does not do.
  readonly property int clockCalendarRows: 6
  readonly property int clockWeekdayHeight: 16
  readonly property int clockCellHeight: 30
  readonly property int clockCellRadius: 9

  // How far a neighbouring month's days are faded. They are still real
  // targets — clicking one jumps to that month — so they read as dimmed
  // rather than disabled.
  readonly property real clockOutsideOpacity: 0.3

  // ---- the pomodoro ------------------------------------------------------
  //
  // Minutes, because that is the unit the technique is described in and the
  // unit anyone changing them thinks in. The service converts once.
  readonly property int pomodoroFocusMinutes: 25
  readonly property int pomodoroShortBreakMinutes: 5
  readonly property int pomodoroLongBreakMinutes: 15

  // How many focus sessions make a cycle: the fourth break is the long one,
  // and the markers under the ring count to this.
  readonly property int pomodoroCycleLength: 4

  // ---- the timer ---------------------------------------------------------
  readonly property var timerPresetMinutes: [1, 5, 10, 15, 25]
  readonly property int timerDefaultMinutes: 5

  // What "+1 min" adds, in seconds — to a running timer or a finished one
  readonly property int timerBumpSeconds: 60

  // The ring both the pomodoro and the timer draw, and the small one the
  // collapsed island shows beside the clock while either runs.
  readonly property int clockRingSize: 116
  readonly property int clockRingThickness: 6
  readonly property int clockPillRingSize: 16
  readonly property int clockPillRingThickness: 2

  // ---- world clocks ------------------------------------------------------
  //
  // Display name and IANA zone. The zone is resolved to a UTC offset once an
  // hour by one short process — QML's engine has no `Intl`, so neither
  // `Qt.formatDateTime` nor `toLocaleString` can be told a timezone, and the
  // offset is the only portable way in. See WorldClockService.
  readonly property var worldClocks: [
      { name: "London", zone: "Europe/London" },
      { name: "New York", zone: "America/New_York" },
      { name: "Tokyo", zone: "Asia/Tokyo" }
  ]

  readonly property int clockCityHeight: 44

  // ---- alarms ------------------------------------------------------------
  //
  // Where the panel's two persisted lists are kept.
  //
  // A fixed directory rather than `Quickshell.stateDir`, which is hashed per
  // config *path* (~/.local/state/quickshell/by-shell/<id>) — running this
  // shell by path instead of by name would silently hand it a different, empty
  // set of alarms. Never the config directory either: that is a live-edited Nix
  // checkout, and state does not belong in something a rebuild overwrites.
  //
  // The services create it (FileView writes a file, not a tree).
  readonly property string cosmosStateDir:
      Quickshell.env("HOME") + "/.local/state/cosmos"

  readonly property string alarmStatePath: cosmosStateDir + "/alarms.json"
  readonly property string taskStatePath: cosmosStateDir + "/tasks.json"

  // ---- the task list -----------------------------------------------------
  //
  // A row is one line of text with a check on the left and a delete on the
  // right, at the height of a device-list row: this is a list of short lines,
  // and a taller row would fit three of them on the page.
  readonly property int clockTaskRowHeight: 34
  readonly property int clockTaskRowSpacing: 3
  readonly property int clockTaskRowRadius: 10
  readonly property int clockTaskInputHeight: 28
  readonly property int clockTaskCheckSize: 18

  readonly property int clockAlarmRowHeight: 48
  readonly property int clockAlarmRowSpacing: 4
  readonly property int clockAlarmRowRadius: 12

  // The day selector in the add form: seven circles across the page.
  readonly property int clockDaySize: 30
  readonly property int clockDaySpacing: 5

  // How far back a missed alarm is still worth ringing.
  //
  // A lid closed at 23:00 and opened at 07:40 should ring the 07:30 alarm; the
  // same lid opened at 16:00 should not — the reminder has stopped being one
  // and become an interruption about this morning. An hour is the span in which
  // "you just missed it" is still true.
  //
  // This only ever applies to a shell that was *running* through the miss: the
  // last-checked moment is deliberately not persisted, so a restart never fires
  // anything retroactively (see AlarmService.lastCheck).
  readonly property int alarmCatchUpMinutes: 60

  // How long a fired alarm keeps the island marked. Longer than an ordinary
  // alert, because an alarm is the one thing here that is meant to interrupt.
  readonly property int alarmRingMinutes: 1

  // ---- control centre --------------------------------------------------
  //
  // The quick settings panel: a surface inside the island like the launcher
  // and an icon's menu, entered by clicking the connectivity indicator.
  //
  // It is one vertical stack at a fixed content width: page dots and a power
  // button in the header, then a 2-column grid of tiles four rows tall that
  // pages sideways, then the brightness, volume and microphone sliders. Only
  // the grid pages — the header and the sliders stay where they are.
  //
  // The grid holds the shell's *actions* as well as its settings now: the
  // island's actions view is gone and this panel is the only place either
  // lives. A tile is the island's one control vocabulary — a circle, a name
  // and a line saying what the thing is doing — and it suits "Screen
  // recording · fullscreen, mic" exactly as well as it suits "Wi-Fi · eduroam",
  // which is what made the merge worth doing rather than bolting a strip of
  // bare circles onto the bottom of the panel.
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

  // The disclosure chevron on a tile that has a strip of options behind it.
  // Smaller than the glyph in the circle: it is a hint about the tile, not a
  // second icon competing with the one that says which control this is.
  readonly property int controlTileChevronSize: 12

  // How many rows of tiles are on screen at once. The grid scrolls past this
  // rather than growing.
  //
  // Four rather than all of them, for the same reason the device list caps at
  // six and the launcher at eight: the panel's height is reserved once in the
  // island's window (DI-003), and a grid that grew with the number of settings
  // would resize the layer surface every time one was added.
  //
  // It was three until the actions moved in. Nineteen tiles over three rows is
  // four pages with one tile on the last — the shape that made the keyboard
  // and the scroll both feel like they had run out of grid — and over four it
  // is three pages with the last two thirds full. Fewer pages is also simply
  // less hunting: a page of a paged grid is a thing you have to go and look at.
  //
  // There is no matching column count, deliberately. Two columns is baked into
  // ControlView's markup — each tile names its own `x`, because the tiles are
  // hand-written one per service rather than built from a model — so a constant
  // here would be a second place to say it and a place for the two to disagree.
  // Two is also the only count that works: a tile is a circle, a name and a
  // status line, and three across `controlWidth` would elide every status into
  // nothing.
  readonly property int controlToggleRows: 4

  // The header: page dots on the left, a power button on the right.
  //
  // The button is smaller than the tile circles it sits above, deliberately.
  // It is the one control in the panel that is not a setting, and the header
  // is chrome rather than a row of controls — a button the full size of a tile
  // circle read as a fifth toggle that had escaped the grid.
  readonly property int controlHeaderButtonSize: 28
  readonly property int controlHeaderGlyphSize: 14

  // The strip is as tall as the thing in it
  readonly property int controlHeaderHeight: controlHeaderButtonSize

  // Between the header and the grid. The tile gap rather than the section gap:
  // the header belongs to the settings half of the panel, it is simply the part
  // of it that is not a setting.
  readonly property int controlHeaderGap: controlTileGap

  // The page indicator: one dot per grid, the current one solid. Small, because
  // it is a position readout and not a control — the dots are not clickable,
  // and anything this size that could be clicked would be a bad target.
  readonly property int controlPageDotSize: 5
  readonly property int controlPageDotSpacing: 5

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

  // The power actions, expanded under the header inside the panel.
  //
  // It is the catalogue's own Power group drawn by the same ActionRow the
  // actions view uses, so the row is one 24px circle tall — which is where
  // `controlPowerRowHeight` comes from rather than being chosen.
  readonly property int controlPowerRowHeight: 24
  readonly property int controlPowerGap: controlTileGap

  // What the section contributes while open: the row plus the gap above it,
  // the same shape ControlDeviceList.openHeight has and for the same reason —
  // a collapsed section must contribute exactly zero.
  readonly property int controlPowerOpenHeight:
      controlPowerGap + controlPowerRowHeight

  // How far the panel's two levels slide past each other as they cross-fade.
  //
  // Small on purpose: it is a hint about direction, not a journey. The island's
  // view conveyor moves a whole panel width because those views are *beside*
  // each other in a cycle; these two are one *inside* the other, and a deep
  // slide would read as a third view arriving rather than as a step down.
  readonly property int controlLevelSlide: 24

  // ---- an action group as a view ---------------------------------------
  //
  // The second level of the panel: the Power group, the screenshot modes, a
  // recording's options. Entering one replaces the grid and the sliders rather
  // than expanding under them, because four to six actions with names, hints
  // and settings are a *list* and a list wants the surface.
  //
  // A row is two lines tall — the action's name and the line the catalogue
  // writes under it — which is the same anatomy a tile has and about the same
  // height. The metrics deliberately echo the icon menu's (a 10-12px corner, an
  // 8px inset, a circle for the glyph): both are lists of things to click
  // inside the island, and there is no reason for them to be two shapes.
  readonly property int controlGroupRowHeight: 40
  readonly property int controlGroupRowSpacing: 2
  readonly property int controlGroupRowRadius: 12
  readonly property int controlGroupRowInset: 8
  readonly property int controlGroupRowGap: 9
  readonly property int controlGroupIconSize: 28
  readonly property int controlGroupGlyphSize: 15

  // The header: the group's icon in a circle, then its name and the line the
  // catalogue writes under it.
  //
  // The same circle the rows use, deliberately — the header is the group and
  // the rows are its actions, so one circle size says they belong to each
  // other. It is *not* nested concentrically into the panel's corner the way
  // the icon menu's indicator is: that trick needs the circle's radius to equal
  // the panel's corner minus its padding, which here would be 16px, and a 16px
  // badge cannot hold a legible glyph. The panel has no corner-concentric
  // circle anywhere else either — its tiles nest into their own capsules.
  readonly property int controlGroupHeaderHeight: controlGroupIconSize
  readonly property int controlGroupHeaderGap: 10

  // How long a destructive row has to be held to fire. The same 900ms
  // HoldToConfirmButton uses, because it is the same confirmation — only drawn
  // as a fill across the row instead of a ring around a circle.
  readonly property int controlGroupHoldDuration: 900

  // The tallest a group can get, for the window's reservation: the largest
  // group in the catalogue is the Power one at six rows, and the recording
  // options come to six as well. Eight leaves room for a group to grow without
  // the layer surface having to resize (DI-003).
  readonly property int controlGroupMaxHeight:
      controlPadding * 2
      + controlGroupHeaderHeight + controlGroupHeaderGap
      + 8 * controlGroupRowHeight + 7 * controlGroupRowSpacing

  // The grid's own height: three rows, whatever the tile count. Fixed rather
  // than derived from how many toggles there are, which is the point of
  // scrolling it — adding a setting must not change the panel's shape.
  readonly property int controlTogglesHeight:
      controlTileHeight * controlToggleRows
      + controlTileGap * (controlToggleRows - 1)

  // The tallest the panel can ever get: the header, the power row open, a full
  // grid, all three sliders, and a device list open under one of them.
  // Reserved in the island's window height for the same reason the launcher's
  // and the menu's maximums are — opening a section changes the height, and a
  // reservation that tracked the live one would resize the Wayland surface in
  // the middle of the morph (DI-003).
  readonly property int controlContentMaxHeight:
      controlHeaderHeight + controlHeaderGap
      + controlTogglesHeight
      + controlSectionGap
      + controlSliderHeight * 3 + controlSliderSpacing * 2
      + controlMenuMaxHeight

  // The taller of the panel's two levels, since the surface reserves whichever
  // is on screen and either may be
  readonly property int controlMaxHeight:
      Math.max(controlContentMaxHeight + controlPadding * 2,
               controlGroupMaxHeight)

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

  // How long `wtype` waits before sending its keystrokes, in milliseconds.
  //
  // The launcher's emoji mode types what you pick, and it can only do that
  // once the island has given the keyboard back and the compositor has
  // refocused the window underneath. This is the wait for that handover, not
  // an animation: it has nothing to match, and it is long enough to be sure
  // rather than as short as it will go — a quarter second nobody notices
  // against an emoji that lands in the wrong window.
  readonly property int typeFocusDelay: 250

  // Unicode's emoji-test.txt, linked here from the `unicode-emoji` package by
  // modules/quickshell.nix. Absent until the system is rebuilt, which the
  // launcher's emoji mode says out loud rather than looking broken.
  readonly property string emojiDataPath:
      Quickshell.env("HOME") + "/.local/share/cosmos/emoji-test.txt"

  // clipcatd's persisted history. The launcher reads it for one thing only:
  // image clips, which clipcat keeps as a PNG per clip in `images/` beside the
  // index and does not hand back over its CLI at all. ClipboardService joins
  // the two on the clip's timestamp — see the note there.
  readonly property string clipboardHistoryPath:
      (Quickshell.env("XDG_CACHE_HOME")
          || Quickshell.env("HOME") + "/.cache")
      + "/clipcat/clipcatd-history"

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
