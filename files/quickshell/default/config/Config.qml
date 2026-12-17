pragma Singleton

import Quickshell
import QtQuick

// The one import out of this directory, and it is safe in the one direction
// that matters: `ThemeService` holds which theme is picked and reads `Themes`
// for its values, and reads nothing from here. Were it to read `Config` back,
// the colours below would be a cycle that resolves to `undefined` instead of
// to an error — which is why the theme *list* moved out of this file.
import "../services"

Singleton {
  id: root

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
  // notificationPadding inset on each side, then 364 to keep the cards the
  // size they already were once the pill was out of the picture.)
  readonly property int notificationToastWidth: cardWidth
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
  // How wide the badge may grow when it holds more than one character, which
  // is the keybinds mode's key combinations. Half the row: past that the
  // action's own name starts eliding, and a cheatsheet that shows the key but
  // not what it does has it backwards.
  readonly property int launcherBadgeMaxWidth: 170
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

  // The icon on a grid cell that has no picture of its own — today the
  // wallpaper mode's Random tile. Smaller than the emoji glyph beside it in
  // the same component: a glyph *is* the content of its cell, while this is a
  // mark on an empty tile standing in a row of photographs, and at 26 it read
  // as a cell that had failed to load its image.
  readonly property int launcherCellIconSize: 20

  // The word under that icon. Small enough to be a caption rather than a row
  // of text in a grid that has none.
  readonly property int launcherCellLabelSize: 10

  // How many "did you mean" rows the dictionary offers *alongside* an answer.
  //
  // When the word was found, the suggestions are a footnote and the entry is
  // the point, so they are kept to a handful — eight near-misses under a word
  // that exists would bury it. When it was not found they are the whole list
  // and take the ordinary result limit instead.
  readonly property int launcherSuggestionsAside: 4

  // The dictionary mode's entry panel: what Enter on one of its rows opens.
  //
  // A panel rather than taller rows, because the two things a dictionary is
  // asked for are different sizes. *Which* meaning is a list — one row per
  // part of speech, 40px like every other row in the launcher. The meaning
  // itself is a page: a definition is a sentence, every sense has one, and
  // WordNet's usage examples are often longer than the gloss. So the list
  // stays a list and the entry gets the whole surface, scrolling.
  //
  // It takes the full height `launcherMaxHeight` already reserves for eight
  // rows, so opening an entry does not resize the island's window — the panel
  // is a page of text inside a surface that was already that tall.
  readonly property int launcherEntryHeight:
      launcherMaxRows * launcherRowHeight
      + (launcherMaxRows - 1) * launcherRowSpacing

  // Inside the panel: the margin the text keeps from the surface's edges, the
  // gap between one sense and the next, and the indent its examples and
  // synonyms sit at under the definition they belong to.
  //
  // The padding is the panel's and not the launcher's, because the launcher's
  // own is tuned to nest the indicator circle in the corner — which is
  // tighter than a page of prose wants to sit, and a row of text that starts
  // where a row's icon starts reads as a row that lost its icon.
  readonly property int launcherEntryPadding: 8
  readonly property int launcherEntrySpacing: 10
  readonly property int launcherEntryIndent: 14

  // One Up/Down in the panel. A line of its own text rather than a row
  // height: the thing being scrolled is prose, so the key should move it by
  // about a line of prose.
  readonly property int launcherEntryStep: 18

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
  // clicked: one view at a time — calendar, weather, pomodoro, timer, world
  // clocks, alarms, tasks, notes — under a bar carrying the tab rail and the
  // page's own actions.
  //
  // **Every view is exactly `clockPageHeight` tall.** That is the panel's one
  // hard rule: the island must not resize while a gesture moves between views,
  // so a page that wants more room elides or scrolls inside itself rather than
  // growing the pill (the alarms list does exactly that). The pill morphs once
  // on the way in and once on the way out, and never in between.
  readonly property int clockWidth: 320
  readonly property int clockPadding: 12

  // A panel corner rather than a capsule one, and the same radius the
  // launcher, the icon menu and the control centre use — see
  // IslandModule.panelCorner.
  readonly property int clockRadius: 20

  // The pager gets the panel's full width now that the dot column is gone.
  // Kept as a name of its own because every page is laid out against it, and
  // the pager being the whole panel is a fact about this layout rather than a
  // definition.
  readonly property int clockPageWidth: clockWidth

  // Derived from the calendar, which is the one page whose height is not a
  // choice: a header, the weekday letters and six rows of cells (see
  // clockCalendarRows). Every other page is laid out to fit this.
  readonly property int clockPageHeight: clockHeaderHeight + clockHeaderGap
      + clockWeekdayHeight + clockCalendarRows * clockCellHeight

  readonly property int clockHeaderHeight: 24
  readonly property int clockHeaderGap: 8

  // ---- the panel's bar ---------------------------------------------------
  //
  // The tab rail on the left, the current page's actions on the right, pinned
  // above the pager — the control centre's shape, for the reason that panel
  // adopted it: the pages are *categories*, and a position readout cannot name
  // one. It replaces the column of dots on the trailing edge, and the dots'
  // other job went with them: paging was Up/Down, which left the arrow keys
  // with nothing to walk a page's own controls with.
  //
  // **Eight tabs and no words on them**, which is where this rail parts from
  // ControlTabs. Three segments can each carry a glyph and the selected one its
  // name in a 276px header; eight cannot — 8 x 28 + 7 x 4 is 252px before the
  // actions get any. So the buttons are 24px, the rail is glyphs with tooltips,
  // and the lit one is what says where you are. 8 x 24 + 7 x 4 = 220, leaving
  // 100 for a cluster of at most three 24px actions.
  readonly property int clockBarButtonSize: 24
  readonly property int clockBarGlyphSize: 13
  readonly property int clockBarHeight: clockBarButtonSize
  readonly property int clockTabGap: 4

  // Between the bar and the pager: the tile gap rather than the section gap,
  // the same call the control centre's header makes — the rail is not a
  // control, but it belongs to the page it names.
  readonly property int clockBarGap: 8

  // Inside the action cluster, and deliberately the *same* as the tab gap
  // rather than a value of its own. The two halves of the bar are one row at
  // one rhythm: a cluster spaced differently from the rail beside it reads as a
  // second bar that happens to be on the same line. (It was 2px, which was too
  // tight to aim into — a reset that close to a start is a mis-press — and then
  // briefly 6, which separated the halves instead of the buttons.)
  readonly property int clockBarActionGap: clockTabGap

  // What the panel measures: the bar, the gap, and the page.
  readonly property int clockPanelHeight:
      clockBarHeight + clockBarGap + clockPageHeight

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

  // ---- the clock group in the collapsed island ---------------------------
  //
  // The time and everything the panel has to say while it is shut, on one
  // shared capsule — see ClockIndicator for why they are one widget and not
  // four. The capsule is the statement that all of it opens the same surface.
  //
  // 24 tall, like every other indicator in that row, so the group sits on the
  // same baseline as the status glyph and the notification badge rather than
  // making the pill taller.
  readonly property int clockGroupHeight: 24

  // The breathing room on each end of the capsule. More than the 6 the bare
  // time used to carry, because there is now a ground behind it and text that
  // touches the end of its own ground reads as clipped.
  readonly property int clockGroupPadding: 9

  // Between the time and the first chip, and between chips. Wide enough that
  // "27°" and "4:12" do not read as one number.
  readonly property int clockGroupSpacing: 8

  // Inside a chip: its glyph (or its ring) and the value beside it.
  readonly property int clockChipGlyphSize: 14
  readonly property int clockChipGap: 3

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

  // The add-a-city mode: a search field and the zones that match it.
  readonly property int clockZoneRowHeight: 30
  readonly property int clockZoneRowRadius: 10

  // How many matches are offered. The list is ~550 zones long and the field is
  // how you narrow it, so an unbounded list would only be a longer way to not
  // find what you are typing — but the matches scroll, so this is a cap on the
  // *work* rather than on what fits: a dozen is a term you can look down.
  readonly property int clockZoneMaxRows: 12

  // ---- weather -----------------------------------------------------------
  //
  // Open-Meteo, which is the one forecast API that needs no key: a key in a Nix
  // checkout is a key in the world, and a weather panel is not worth a secret.
  // One `curl` per refresh, parsed in QML — see WeatherService.
  //
  // A fixed place rather than IP geolocation. Geolocation is a second network
  // call to a second service that can be wrong by a country, and a laptop that
  // silently reported the weather at its VPN exit would be worse than one that
  // reported the weather where you live. Change these two numbers to move it.
  readonly property real weatherLatitude: 6.6885
  readonly property real weatherLongitude: -1.6244
  readonly property string weatherPlace: "Kumasi"

  // Celsius and km/h, or Fahrenheit and mph. One switch rather than two,
  // because nobody wants one of each.
  readonly property bool weatherMetric: true

  // How often the reading is refreshed, in minutes. Fifteen is Open-Meteo's own
  // update cadence for current conditions, so polling faster asks the same
  // question twice and gets the same answer.
  readonly property int weatherRefreshMinutes: 15

  // How long a reading stays worth showing without a successful refresh. Past
  // this the panel and the pill say so rather than presenting six-hour-old
  // numbers as the weather — the one failure mode a cached reading has.
  readonly property int weatherStaleMinutes: 180

  // How many days the forecast row shows, today included. Four fits across
  // `clockPageWidth` at a legible size; the API will give sixteen.
  readonly property int weatherForecastDays: 4

  // The hourly strip under it: the next few hours from now. Six, for the same
  // reason — it is a row, and a row has a width.
  readonly property int weatherForecastHours: 6

  readonly property int weatherDayWidth: 56
  readonly property int weatherHourHeight: 46

  // The daily row. Today's column is bedded in a tinted card, and the card is
  // what sets the band's height: text that runs to its own edges reads as a
  // clipped cell rather than a card, so the column inside is inset on every
  // side and the row is that much taller. 4 of label, 18 of glyph, 12 and 10 of
  // temperatures, 3 of spacing three times, and 10 of padding top and bottom.
  readonly property int weatherDayPadding: 10
  readonly property int weatherDaySpacing: 3
  readonly property int weatherDayHeight: 73
  readonly property int weatherDayRadius: 12

  // Between one day's card and the next. Halved onto each side, because the
  // card is centred in its share of the row rather than laid out with a gap.
  readonly property int weatherDayInset: 3

  // Between the three bands — now, the hours, the days.
  readonly property int weatherBandGap: 10

  // ---- sticky notes ------------------------------------------------------
  //
  // Two columns of cards, because that is what a sticky note looks like and a
  // one-line row is what the task list already is: the two pages would be the
  // same page otherwise. Three rows fit the panel and the rest scrolls.
  readonly property int clockNoteColumns: 2
  readonly property int clockNoteGap: 8
  readonly property int clockNoteHeight: 66
  readonly property int clockNoteRadius: 12
  readonly property int clockNotePadding: 8

  // How much of a note a card shows. The rest is reached by opening it, which
  // is also the only way to edit one.
  readonly property int clockNoteMaxLines: 3

  // The colours a note can wear, as token names rather than values: a theme
  // that changes its accents must move the notes with it, and a hex here would
  // be the one thing in the panel that did not follow (see ThemeService).
  //
  // The first is the default, and "plain" is the island's own foreground — a
  // note that is just a note.
  readonly property var noteColors: [
      "amber", "green", "blue", "pink", "purple", "plain"
  ]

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

  // The world clocks' own list, once the panel grew a way to add one. Seeded
  // from `Config.worldClocks` on a first run and the user's from then on —
  // which is why the config entry stays: it is the default, not the setting.
  readonly property string worldClockStatePath: cosmosStateDir + "/worldclocks.json"
  readonly property string taskStatePath: cosmosStateDir + "/tasks.json"
  readonly property string noteStatePath: cosmosStateDir + "/notes.json"

  // The last weather reading, cached for a different reason than the lists
  // above are persisted: a note is written down and must survive, where a
  // reading is only ever a few minutes old. What this file buys is the *first
  // frame* — the island's pill shows the weather, and a shell that had just
  // started would otherwise draw a dash there for however long the fetch takes
  // (and for the whole session with no network). A stale reading with its age
  // on it is a better answer than no reading.
  readonly property string weatherStatePath: cosmosStateDir + "/weather.json"

  // The chosen wallpaper, here rather than in `Quickshell.stateDir` where it
  // started. Two reasons, and the first is a bug this path fixes:
  //
  // `Quickshell.stateDir` is per *configuration*, keyed by a hash of the path
  // the shell was launched from — so switching between a store symlink and a
  // `my.liveFilesRoot` checkout silently moves the shell to a fresh state
  // directory and the wallpaper reverts to the default. There are three such
  // directories under ~/.local/state/quickshell/by-shell on this machine, each
  // holding a different wallpaper: that is three times the choice was lost.
  //
  // Second, the lock screen is a separate configuration and so gets a
  // different hash again. A wallpaper only the island can find is one the lock
  // cannot put on screen.
  readonly property string wallpaperStatePath: cosmosStateDir + "/wallpaper"

  // The theme, written out *resolved* — the id, and the colours it came to.
  //
  // Here rather than in `Quickshell.stateDir` for the reason the wallpaper is
  // (that path is per-configuration), and carrying the whole token set rather
  // than just the id for a second reason: **the lock screen is a different
  // Quickshell configuration and cannot import this one.** Measured —
  // `import "../default/config"` from there logs `Module path … is outside
  // of the config folder` and every lookup comes back `undefined`.
  //
  // A symlinked singleton *is* resolved (also measured), but a relative link
  // across the two trees only survives `my.liveFilesRoot`: installed, each
  // configuration is its own store path and `../../shared` escapes it.
  //
  // So the island publishes its colours and the lock reads them. No shared
  // code, nothing to keep in step, and it keeps working for a theme whose
  // values were computed rather than written — a wallpaper-derived one, say.
  readonly property string themeStatePath: cosmosStateDir + "/theme.json"

  // Locking the screen, in one place because two things ask for it: the
  // catalogue's `power.lock` action and the closed-lid mode, which locks on
  // the way down (TogglesService).
  //
  // `files/quickshell/lock`, a second Quickshell *configuration*, and the
  // same command both idle daemons run (modules/hyprland.nix,
  // modules/sway.nix). `-n` exits immediately when a lock is already up,
  // which is what makes it safe to call from a place that cannot know.
  readonly property string lockCommand: "quickshell -n -c lock"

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

  // How much of the list is done, as a bar across the top of the page. It
  // replaced a "2 left of 5" line at `clockHeaderHeight`, so the page is 20px
  // taller for it — which is most of a row. Thin enough to read as a rule
  // rather than a control: nothing about it is draggable.
  readonly property int clockTaskProgressHeight: 4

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

  // How soon an alarm has to be before the collapsed island mentions it.
  //
  // The pill reports what is *happening*, and an alarm set for tomorrow morning
  // is not. Ninety minutes is roughly "this is the next thing on your clock" —
  // near enough that knowing about it can change what you do now, far enough
  // that it is not simply the alarm going off. Past this the alarm still exists
  // and the panel still says so; the pill just has nothing urgent to report.
  readonly property int alarmImminentMinutes: 90

  // ---- night light -------------------------------------------------------
  //
  // The warmth range the slider spans, in kelvin. 6500 is daylight — the top of
  // the range is "no shift at all", which is what the toggle being off already
  // means, so the slider's full-cold end agreeing with it is the point rather
  // than a redundancy. 2500 is deep candlelight and about as far as a screen can
  // go while text is still comfortable.
  //
  // hyprsunset will take values outside this; the range is a judgement about
  // what is useful, and TogglesService clamps to it.
  readonly property int nightLightMinTemperature: 2500
  readonly property int nightLightMaxTemperature: 6500

  // Where it starts: warm enough to read as evening light without going orange.
  readonly property int nightLightDefaultTemperature: 4000

  // ---- control centre --------------------------------------------------
  //
  // The quick settings panel: a surface inside the island like the launcher
  // and an icon's menu, entered by clicking the connectivity indicator.
  //
  // One vertical stack at a fixed content width, in three parts: a **tab rail**
  // and the power button in the header, then **one page at a time** of the
  // three the panel has (Connect, System, Tools), then the brightness, volume
  // and microphone sliders. Only the middle part changes — the rail and the
  // sliders are furniture — though the sliders *do* move when the page does
  // now: a page is as tall as its own rows of tiles, so the panel ends under
  // the last one. See the note on controlPageHeight below.
  //
  // **Two shapes, and the metrics here are what keep them apart.** A *setting*
  // and an *action* are both a capsule tile — a circle, a name and a line saying
  // what the thing is doing. A *level* is a full-width slider pill. An
  // *action* was a full-width row for one revision, on the argument that
  // "Fullscreen · 3s · mic" does not fit beside a 34px circle in half a panel —
  // which is true, and the readout moved to the tooltip instead. Anything with
  // a level behind it wears a chevron, and the chevron is a target rather than
  // a decoration.
  //
  // A *group* of actions, the panel's second level, is still rows — the only
  // rows left — and they are the shape the Tools page briefly was.
  //
  // The page dots are gone with the grid that paged sideways under them. A dot
  // can say "you are on the second of two" and nothing else, and the pages are
  // now *categories* rather than overflow — so the indicator has to be able to
  // name them, which is what the rail is.
  //
  // Each control carries its own dim surface (a capsule behind a tile or a row,
  // the track behind a slider), and nothing groups them — which is why there
  // are no container metrics here. A box around a page or around the sliders
  // would be a second outline inside the island's own.

  // Fixed, unlike the launcher's and the menu's bounds. Those grow with their
  // content because their content is text of unknown length; this panel's
  // content is a grid and three full-width sliders, and a width that moved
  // with the longest status line would wobble the island every time a device
  // name or an SSID changed underneath it.

  // 320 rather than 300, and the clock panel's 344 total is the reason it is
  // this number: both of the island's big panels are the same width now, and
  // the measurement that forced it was the Tools page's labels.
  //
  // That measurement was done against the wrong arithmetic, and the correction
  // is worth keeping because it is a trap about where the padding lives. The
  // note here used to say a tile's text column was
  // `(width - 2*padding - tileGap)/2` less the circle and two insets — 87px at
  // 320. It is not: the padding belongs to the *slot* that holds this view, not
  // to the view, so the tile grid gets the full `controlWidth`. A tile is 156
  // wide (`islandDebug ring`: `ControlToggle w=156`) and its text column is 99,
  // or 81 with a chevron's column reserved. The conclusion the wrong number
  // reached still held — every tool label fits — because the real figure is
  // *larger*; it only mattered once the chevron needed paying for, which is
  // where the re-measurement happened (see ControlToggle).
  readonly property int controlWidth: 320
  readonly property int controlPadding: 12

  // What the control centre actually measures on screen: its view's own
  // width plus the padding the slot insets it by (320 + 2*12 = 344), which
  // is the number IslandModule arrives at as the pill's width while the
  // control slot is active — see IslandModule.activeSlotWidth.
  //
  // Derived rather than written out, so it cannot drift from the panel it
  // is named after.
  readonly property int controlPanelWidth: controlWidth + controlPadding * 2

  // The width shared by every card that floats under the pill rather than
  // inside it: the alert stack's cards, the OSDs riding that stack, and the
  // notification toasts.
  //
  // It is the control centre's width because that is the panel the cards
  // most often hang beneath — change the volume from the panel's slider and
  // the OSD used to pop a narrower pill directly below a wider one, two
  // edges where there should be one. Pinned to a *panel* width and not to
  // the pill's live width, which breathes with whichever view is open.
  readonly property int cardWidth: controlPanelWidth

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

  // The disclosure chevron on a tile that has a level behind it. Smaller than
  // the glyph in the circle: it is a hint about the tile, not a second icon
  // competing with the one that says which control this is.
  readonly property int controlTileChevronSize: 12

  // The gap between the text column and the chevron's column.
  //
  // 6 rather than the 9 the text uses after the circle, and the three pixels it
  // saves are a label's margin: the chevron is centred now and the text column
  // reserves its width (see ControlToggle), which leaves 81px for a name on a
  // tile that has one. "Record audio" is 78.4 of it at 12px. A 9px gap would
  // have cost that tile its name for the sake of three pixels of air.
  readonly property int controlTileChevronGap: 6

  // What you have to hit to use it, because the chevron is a *target* now and
  // not only a sign that a right click would do something.
  //
  // A square around the glyph rather than the full-height trailing column a
  // tool row gets, and that difference is forced by the width: a legible
  // column would take 30 of the ~80px a tile has for text, and "Power saver"
  // does not survive that. 24px is the smallest comfortable target, and it sits
  // *inside* the tile — so a near miss works the tile instead, which is the
  // right failure. You wanted this control either way.
  readonly property int controlTileChevronHit: 24

  // How many rows of tiles a settings page holds. **A page never scrolls past
  // this — it is a bound on the category, not a window onto it.**
  //
  // Four, for the same reason the device list caps at six and the launcher at
  // eight: the panel's height is reserved once in the island's window
  // (DI-003), and a page that grew with the number of settings would resize
  // the layer surface every time one was added.
  //
  // Which makes this the number that decides when a category has to give
  // something up to a level of its own. It already has, twice: the two input
  // placeholders are one "Input devices" tile over a group holding both, and
  // the power profile and the theme each keep one tile over the group that
  // names their three choices. Eight slots per page is a budget, and spending
  // it on a control nobody reaches for is what put nineteen tiles in this panel
  // the first time.
  //
  // There is no matching column count, deliberately. Two columns is baked into
  // ControlTileGrid's arithmetic — the tiles are hand-written one per service
  // rather than built from a model — so a constant here would be a second place
  // to say it and a place for the two to disagree. Two is also the only count
  // that works: a tile is a circle, a name and a status line, and three across
  // `controlWidth` would elide every status into nothing.
  readonly property int controlToggleRows: 4

  // The header: the tab rail on the left, the power button in the corner.
  //
  // Nothing else is in it any more. It held a run of six 28px action circles —
  // screenshot, two recordings, the colour picker, dictation, the assistant —
  // which is what this whole shape is a correction of: six unlabelled circles
  // at a width where a tooltip was the only thing that could tell them apart,
  // three of them with a second level behind a right click nothing advertised.
  // They are rows on the Tools page now, and the header has room to say where
  // you are instead.
  //
  // 28px is still the size, and still for the measured reason: a 24px circle
  // holds no legible glyph at `controlHeaderGlyphSize`.
  readonly property int controlHeaderButtonSize: 28
  readonly property int controlHeaderGlyphSize: 14

  // The strip is as tall as the thing in it
  readonly property int controlHeaderHeight: controlHeaderButtonSize

  // Between the header and the page under it. The tile gap rather than the
  // section gap: the rail belongs to the page it names, it is simply the part
  // of it that is not a control.
  readonly property int controlHeaderGap: controlTileGap

  // ---- the tab rail ------------------------------------------------------
  //
  // One segment per page, and **the selected segment carries the page's name
  // while the others are bare glyphs**. That is the whole of the design: three
  // icons alone would be a guess (which of a bolt and a gauge is the one with
  // the screenshot behind it?), three icons with three labels is 210px of text
  // in a 276px header, and a title over the panel would name the only thing it
  // could be. Naming the one you are on costs the width of one word and answers
  // both questions at once — where am I, and where else is there.
  //
  // A segment is a capsule as tall as the header, so the rail and the power
  // button in the opposite corner are the same object at two widths. The
  // selected one's width animates, which is safe here and nowhere near DI-004:
  // the header's *height* is fixed, so a width that eases changes nothing the
  // panel's own height is computed from.
  readonly property int controlTabGap: 4
  readonly property int controlTabLabelGap: 6
  readonly property int controlTabLabelSize: 11

  // The selected capsule's trailing padding, matched to the leading inset a
  // glyph centred in a `controlHeaderButtonSize` circle already has — so the
  // word sits the same distance from the capsule's end as the glyph does from
  // its start.
  readonly property int controlTabLabelPad:
      (controlHeaderButtonSize - controlHeaderGlyphSize) / 2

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
  // ---- an action as a row ------------------------------------------------
  //
  // The Tools page: a screenshot, the two recordings, the colour picker,
  // dictation and the assistant, one row each. They were a run of 28px circles
  // in the header, and the row is the correction — what an action has to say is
  // "Fullscreen · 3s · mic", "Recording", "Not answering yet", and a circle can
  // say that a glyph is lit.
  //
  // Six of them is what fixes the height: six rows have to come to about the
  // four rows of tiles a settings page is, so one page box can hold either (see
  // controlPageHeight). 36px is the tallest that works and the shortest that
  // holds two lines of text with room to breathe — the group rows are 40, and
  // this is the same anatomy at the same width, so landing close to them is
  // the point rather than a coincidence.
  // Retained for the group rows the tool tiles' chevrons open, which are the
  // same shape at the same width. The Tools *page* is a tile grid now, so the
  // row count that used to set the panel's height is gone with it.
  readonly property int controlToolRowHeight: 36
  readonly property int controlToolRowSpacing: 2

  // A capsule, like a tile, with the glyph's circle nested concentrically into
  // the rounded end: the inset plus half the circle is exactly half the row,
  // which *is* the capsule's radius. Derived for the reason
  // `controlTileInset` is — changing the height or the circle alone would break
  // the concentricity silently, and this way the number that has to follow
  // does.
  readonly property int controlToolIconSize: 26
  readonly property int controlToolGlyphSize: 14
  readonly property int controlToolRowInset:
      (controlToolRowHeight - controlToolIconSize) / 2
  readonly property int controlToolRowGap: 9
  readonly property int controlToolChevronSize: 13

  // The chevron's own column at the trailing end of a row, which — unlike a
  // tile's — is a full-height target: a row has the panel's whole width, so
  // taking 30px off the text column still leaves 190 for a name and a status
  // line. That is the one difference between the two shapes, and it is why a
  // tile's chevron is a square around the glyph and this one is a column.
  readonly property int controlToolChevronZone: 30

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

  // ---- the picker: Wi-Fi networks and Bluetooth devices -------------------
  //
  // The second level behind the Wi-Fi and Bluetooth tiles' chevrons. **A row
  // here is a group row** — the same 40px height, corner, inset, circle and
  // glyph (`controlGroupRow*` above) — because it is the same kind of thing: a
  // list of things to click, inside the island, at this width. Two shapes for
  // that would be two shapes to keep in step.
  //
  // What a picker adds to a group is a header and a window, and both are
  // because the list is *live*: a group has four to six rows the catalogue
  // wrote down, where this has however many SSIDs are in the air.
  //
  // The header is one line, and it is the one place a second-level surface in
  // this panel has one — groups deliberately have none (see ControlGroupView:
  // a group opens already explained by the tile that was pressed). A picker
  // needs it for the thing a tile cannot say: that a scan is *running*, and
  // how many results it has. "Scanning…" moving to "11 networks" is the only
  // feedback a radio search can give, and without it an empty list and a
  // search in progress look identical.
  readonly property int controlPickerHeaderHeight: 20
  readonly property int controlPickerHeaderGap: 8

  // Rows at once. Past this the list scrolls inside the surface rather than
  // growing it, the same bound the device lists and the launcher have, and for
  // the same hard reason: the island reserves its height once (DI-003), and a
  // surface that grew with the number of access points in range would resize
  // the layer surface every time a neighbour's router came up.
  //
  // Five rather than the device list's six, because of the header above them:
  // five rows plus a header is six rows' worth of surface.
  readonly property int controlPickerMaxRows: 5

  // The passphrase field, under the row that is asking for one. It expands
  // *inside* the list — pushing the rows below it down — rather than over
  // them, which is the shape every other expansion in this panel has (a
  // slider's device list, the night light's warmth).
  readonly property int controlPickerAuthHeight: 34
  readonly property int controlPickerAuthGap: 6
  readonly property int controlPickerAuthInset: 12

  // The trailing control on a row that has one: forget this network, forget
  // this device. A circle the size of the row's own glyph circle less a hair,
  // so it reads as a button *in* the row rather than a second icon competing
  // with the one that says what the row is.
  readonly property int controlPickerActionSize: 24
  readonly property int controlPickerActionGlyph: 12

  // The tallest a picker can get: a header, five rows, and a passphrase field
  // open under one of them. Folded into `controlMaxHeight` below for the
  // window's reservation.
  readonly property int controlPickerMaxHeight:
      controlPadding * 2
      + controlPickerHeaderHeight + controlPickerHeaderGap
      + controlPickerMaxRows * controlGroupRowHeight
      + (controlPickerMaxRows - 1) * controlGroupRowSpacing
      + controlPickerAuthGap + controlPickerAuthHeight

  // ---- the tallest page -------------------------------------------------
  //
  // **A page is as tall as its own rows of tiles**, not a fixed box: the panel
  // ends under the last tile, and changing tabs resizes it. The arithmetic for
  // that is ControlTileGrid's, which counts its own children — this is only the
  // *worst case*, and the one thing it is still for is the window's
  // reservation below.
  //
  // It was the panel's one hard rule until it was asked to stop being: every
  // page the same height, so nothing under the pager moved when the page did.
  // The clock panel still works that way, and the trade is recorded in
  // ControlTileGrid and ControlView — the panel animates between heights on the
  // pill's own duration, and the height it animates *to* stays a step function
  // of which page is showing, which is what keeps DI-004 off it.
  readonly property int controlTilesHeight:
      controlTileHeight * controlToggleRows
      + controlTileGap * (controlToggleRows - 1)

  // One shape for every page now, which is the simplification the Tools grid
  // bought: this used to be `max(tiles, tool rows)` because the two pages were
  // laid out differently — four rows of tiles came to 216 and six rows of
  // actions to 226, so a settings page ended ten pixels above where the Tools
  // page did. Three tile grids have one height by construction.
  // The deepest grid any page has — four rows, which is Tools with its seven
  // tiles. Only the window's height reservation reads this: a surface that
  // resized its Wayland buffer per page change would resync with the compositor
  // mid-morph (DI-003), so the window reserves the worst case once and the
  // panel moves inside it.
  readonly property int controlPageHeight: controlTilesHeight

  // Between one page and the next in the strip. The pages are laid end to end
  // with a gap, so the one waiting off the right edge cannot show a sliver of
  // its first column while the strip is mid-slide.
  readonly property int controlPageGap: controlTileGap

  // The tallest the panel can ever get: the header, a page, all three sliders,
  // and a device list open under one of them. Reserved in the island's window
  // height for the same reason the launcher's and the menu's maximums are —
  // opening a list changes the height, and a reservation that tracked the live
  // one would resize the Wayland surface in the middle of the morph (DI-003).
  readonly property int controlContentMaxHeight:
      controlHeaderHeight + controlHeaderGap
      + controlPageHeight
      + controlSectionGap
      + controlSliderHeight * 3 + controlSliderSpacing * 2
      + controlMenuMaxHeight

  // The tallest of the panel's levels, since the surface reserves whichever is
  // on screen and any of them may be: the panel itself, an action group, or one
  // of the two pickers.
  readonly property int controlMaxHeight:
      Math.max(controlContentMaxHeight + controlPadding * 2,
               Math.max(controlGroupMaxHeight, controlPickerMaxHeight))

  // How many arriving cards the pill stacks at once
  readonly property int notificationMaxToasts: 3

  // Fallback lifetime for a toast whose sender asked for no timeout, and the
  // shorter life a low-priority card gets when the sender left it open
  readonly property int notificationToastDuration: 5000
  readonly property int notificationLowToastDuration: 3000

  // ---- colour -------------------------------------------------------------
  //
  // **Every colour in the shell comes through here, and none of them are
  // written here.** Three layers sit behind this block: `Tailwind` holds the
  // primitives, `config/Themes.qml` turns a Tailwind scale into shadcn's
  // semantic roles, and `ThemeService` holds which theme is picked. This is
  // just the names views bind to.
  //
  // The list of themes moved out of this file to `Themes.all`. It used to live
  // here with a note saying nothing applied it yet and that, when theming
  // became real, "each entry grows the palette it names and Config's own
  // colours below become reads of the active one". That is what these are.
  //
  // ---- the shadcn roles ---------------------------------------------------
  //
  // Named exactly as shadcn names them, so a component described anywhere in
  // those terms reads straight across. Pairs go together: whatever sits *on*
  // `card` is `cardForeground`, and reaching for `foreground` over a card is
  // the mistake the pairing exists to stop.
  property color background: ThemeService.tokens.background
  property color foreground: ThemeService.tokens.foreground

  property color card: ThemeService.tokens.card
  property color cardForeground: ThemeService.tokens.cardForeground

  property color popover: ThemeService.tokens.popover
  property color popoverForeground: ThemeService.tokens.popoverForeground

  property color primary: ThemeService.tokens.primary
  property color primaryForeground: ThemeService.tokens.primaryForeground

  property color secondary: ThemeService.tokens.secondary
  property color secondaryForeground: ThemeService.tokens.secondaryForeground

  property color muted: ThemeService.tokens.muted
  property color mutedForeground: ThemeService.tokens.mutedForeground

  // Hover, throughout. shadcn's own components spell it `hover:bg-accent`, and
  // this shell had been spelling it `Qt.alpha(foregroundColor, 0.12)` at a few
  // dozen call sites, each of which was a colour no theme could reach.
  property color accent: ThemeService.tokens.accent
  property color accentForeground: ThemeService.tokens.accentForeground

  property color destructive: ThemeService.tokens.destructive
  property color destructiveForeground: ThemeService.tokens.destructiveForeground

  property color border: ThemeService.tokens.border
  property color input: ThemeService.tokens.input

  // The keyboard selection ring — IslandModule.selectionRing. shadcn carries a
  // token for exactly this and this shell had built the subsystem without one.
  property color ring: ThemeService.tokens.ring

  // The two roles shadcn has no word for, because a web component library
  // never has to draw the thing behind itself.
  property color scrim: ThemeService.tokens.scrim
  property color shadowColor: ThemeService.tokens.shadow

  // ---- the accents --------------------------------------------------------
  //
  // Identity colours: the launcher's six mode circles, the OSD bars, the
  // status colours. A theme may override any of them and the three authored
  // ones do, because Tailwind's sky-400 in a Gruvbox panel is the one thing
  // that gives away a skin.
  property color dangerColor: ThemeService.accents.danger
  property color successColor: ThemeService.accents.success
  property color warningColor: ThemeService.accents.warning
  property color infoColor: ThemeService.accents.info

  property color volumeColor: ThemeService.accents.volume
  property color backlightColor: ThemeService.accents.backlight

  property color appsColor: ThemeService.accents.apps
  property color actionsColor: ThemeService.accents.actions
  property color shellColor: ThemeService.accents.shell
  property color emojiColor: ThemeService.accents.emoji
  property color dictionaryColor: ThemeService.accents.dictionary
  property color themeColor: ThemeService.accents.theme

  // The system status gauges and the status indicator's arcs. Tone-aware
  // like every other accent, which is the whole point: these were literals
  // chosen against a near-black pill and they did not survive a light theme.
  property color cpuColor: ThemeService.accents.cpu
  property color gpuColor: ThemeService.accents.gpu
  property color ramColor: ThemeService.accents.ram
  property color diskColor: ThemeService.accents.disk
  property color batteryColor: ThemeService.accents.battery
  property color tempColor: ThemeService.accents.temp
  property color networkColor: ThemeService.accents.network

  // ---- the names the shell was written against ----------------------------
  //
  // Kept, and kept deliberately rather than as a migration shim that someone
  // will "finish" later. There are 485 colour reads across this tree and 335
  // of them say `foregroundColor`; rewriting all of them in one pass would be
  // a change nobody could review against a screenshot. These are one line each
  // and they make the whole shell themed today, which is the point.
  //
  // What they are *not* is a licence to keep writing `Qt.alpha(foregroundColor,
  // 0.16)` in new code. That idiom is what made the shell untheme-able: an
  // alpha over an unknown background is a colour no token can move. New code
  // says `border`, `muted`, `accent`.
  readonly property color foregroundColor: root.foreground
  readonly property color backgroundColor: root.background

  readonly property color greenColor: root.successColor
  readonly property color amberColor: root.warningColor
  readonly property color blueColor: root.infoColor
  readonly property color purpleColor: root.volumeColor
  readonly property color tealColor: root.appsColor
  readonly property color pinkColor: root.shellColor
  readonly property color orangeColor: root.emojiColor
  readonly property color skyColor: root.dictionaryColor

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
  // The frame around the screen (modules/frame).
  //
  // **Deliberately outside the theme system**, and the one colour in this
  // file that is a literal. The frame is not a surface of the shell — it is
  // the edge of the display, and what it wants to be is the same black as
  // the bezel it continues. A frame that changed colour with the theme drew
  // attention to itself every time, which is the opposite of its job.
  //
  // Change it here. It is a plain property with no binding behind it, so
  // this line is the whole of it.
  readonly property color frameColor: "#000000"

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

  // WordNet's database directory, linked here from the `wordnet` package by
  // modules/quickshell.nix.
  //
  // Only the *index* files are read from it, and only their first column: the
  // 147,000 words WordNet knows, which is what the dictionary mode's fuzzy
  // search ranks a misspelling against. The definitions come from `wn`
  // itself, which carries this path compiled in and needs nothing from here —
  // so this exists for the one thing the binary cannot answer, "which word
  // did you mean".
  //
  // Absent until the system is rebuilt, which leaves the mode exact-only
  // rather than broken (DictionaryService.loadIndex).
  readonly property string wordnetDictDir:
      Quickshell.env("HOME") + "/.local/share/cosmos/wordnet/dict"

  // How long the dictionary mode waits for the typing to stop before asking
  // WordNet, in milliseconds.
  //
  // Every other mode answers a keystroke from something already in memory;
  // this one answers it with a subprocess, so without a wait "dictionary" is
  // ten `wn` runs of which nine are for prefixes nobody asked about. Long
  // enough to cover the gap between two keys typed in one word, short enough
  // that the definition is there by the time the eye has left the field.
  readonly property int dictionaryLookupDelay: 220

  // ---- dictation --------------------------------------------------------
  //
  // whisper.cpp's model, linked here from the Hugging Face release by
  // modules/quickshell.nix. Absent until the system is rebuilt, which is a
  // session that opens, says nothing and reports the reason through
  // `ipc call dictation state`.
  //
  // medium.en rather than medium: the English-only models are meaningfully
  // more accurate at the same size, and this shell dictates in English. To
  // dictate in anything else, change the file here *and* the derivation in
  // modules/quickshell.nix, and drop the `-l en` in DictationService.
  readonly property string whisperModel:
      Quickshell.env("HOME") + "/.local/share/cosmos/whisper/ggml-medium.en.bin"

  // Threads whisper decodes with. Dictation competes with whatever you are
  // dictating *into*, so this is deliberately not every core: the medium
  // model saturating a laptop makes the editor you are typing into stutter,
  // which is the one thing the feature must not do.
  readonly property int whisperThreads: 6

  // Longest single utterance, in milliseconds. Whisper transcribes a block
  // once voice activity stops; this caps how long it will go on listening to
  // someone who does not pause.
  readonly property int whisperUtteranceMs: 10000

  // How loud counts as speech, 0..1. whisper-stream's own default, kept
  // because it is tuned against the same VAD this uses.
  readonly property real whisperVadThreshold: 0.6

  // How long to wait for whisper to say it is listening before giving up, in
  // milliseconds. Generous: loading the medium model off a cold page cache is
  // seconds of work, and giving up on a session that was about to start is
  // worse than waiting a moment longer for one that was not.
  readonly property int whisperStartupTimeout: 45000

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
  // ---- changing theme is a transition, not a cut --------------------------
  //
  // One `Behavior` per role, here on the singleton, which is the whole of it:
  // every colour in the shell is a binding onto one of these, so animating
  // them animates all 485 reads at once. No view knows this is happening and
  // no view had to be told.
  //
  // This is a dividend of the token layer rather than a feature bolted onto
  // it. There is nowhere to hang a `Behavior` on a `Qt.alpha(foregroundColor,
  // 0.16)` written inline in a delegate; there is exactly one place to hang
  // one on `border`.
  //
  // **Gated until the shell has loaded.** A `Behavior` fires on the first
  // binding evaluation too, so without the gate every surface would fade up
  // from transparent on startup — a quarter-second of the shell assembling
  // itself in front of the user. This flips on once, after the first frame
  // has been painted in the real colours.
  property bool themeTransitions: false

  Component.onCompleted: Qt.callLater(function() { root.themeTransitions = true; })

  // Slower than `durationStandard`, which is the vocabulary for one panel
  // morphing. Re-colouring the whole desktop is a larger gesture than any
  // single surface makes, and at 250ms it reads as a glitch rather than as a
  // change of clothes.
  readonly property int themeTransitionDuration: 420

  Behavior on background {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on foreground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on card {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on cardForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on popover {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on popoverForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on primary {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on primaryForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on secondary {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on secondaryForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on muted {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on mutedForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on accent {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on accentForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on destructive {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on destructiveForeground {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on border {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on input {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on ring {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on scrim {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on shadowColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on dangerColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on successColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on warningColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on infoColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on volumeColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on backlightColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on appsColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on actionsColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on shellColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on emojiColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on dictionaryColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on themeColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on cpuColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on gpuColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on ramColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on diskColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on batteryColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on tempColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

  Behavior on networkColor {
    enabled: root.themeTransitions
    ColorAnimation {
      duration: root.themeTransitionDuration
      easing.type: root.easingStandard
    }
  }

}
