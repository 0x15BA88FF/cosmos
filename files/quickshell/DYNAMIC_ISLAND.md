# Dynamic Island — Agent Guide

Primary technical reference for the Quickshell Dynamic Island. **Read this before modifying
anything in `files/quickshell/default/modules/island`, `modules/alerts`, `modules/notifications`,
`modules/common`, or `services/IslandService.qml`.**

This describes the system **as it is today**, not as it is proposed to become. Where the current
design is known to be wrong, it says so.

- Repo-wide rules: [`RULES.md`](../../RULES.md), [`AGENTS.md`](../../AGENTS.md)

> **`DI-NNN` identifiers are citations, not links.** They name findings from the issue tracker and
> refactor plan this document outlived. The numbers stay stable because 25 of them are cited from
> the QML itself; what each one established is recorded here, in the section it belongs to.

> **Before you "fix" a hover, tooltip or input bug, read DI-006, DI-008 and DI-019.** Two separate
> investigations have already drawn the wrong conclusion about the Wayland input region. The region
> is correct. The problem is almost always an item that looks inactive but is still in the scene.

---

## 1. Overview

### What it is

A Hyprland/Quickshell top-centre shell surface in the style of Apple's Dynamic Island: a small pill
that appears at the top of the screen, expands on hover, cycles between views, and morphs into
larger surfaces (an expanded media card, the notification centre).

It lives in one Wayland layer-shell window on the `overlay` layer, plus a second full-screen
`top`-layer window used only as a dim backdrop while pinned.

### The two panel types — do not confuse them

| | **Main Island** | **Alerts** |
|---|---|---|
| Component | `modules/island/IslandModule.qml` → `pill` | `modules/alerts/AlertStack.qml` |
| What it is | One pill the user drives: hover to open, cycle views, click controls | Transient OSD/notification cards that appear by themselves and expire |
| Content | exactly one of: the view conveyor, status, speech, the omni launcher, a tray item's menu, the control centre, the clock panel, the assistant, media card, notification centre | a priority-ordered stack of independent cards |
| Lifetime | persistent while the island is open | each card has its own timeout and removes itself |
| Input | hover, click, scroll, keyboard ring | hover (pauses expiry), click/right-click (dismiss), horizontal swipe (fling away) |
| State owner | `services/IslandService.qml` | `services/AlertService.qml` |
| Architectural health | **this is where the problems are** | **healthy — leave it alone** |

They share one window and one vertical arrangement: the floating stacks sit where the island would
be while the island is hidden, and are pushed below the pill while the island shows. That is the
*only* coupling between them.

**There is a third thing in that arrangement: the notification toast stack.** It is not an island
surface and not an `AlertService` alert, but it behaves like an alert and lives in the alert region
(see the table below). Reading order, top to bottom: pill, toasts, alerts.

| | toasts (`NotificationToast`) | alerts (`AlertStack`) |
|---|---|---|
| Content owner | the notification server, via `NotificationService.toasts` | each alert in `modules/alerts/views/`, via `AlertService.register` |
| Stack owner | itself (a plain `Column` + `Repeater`) | `AlertService`'s priority-sorted `ListModel` |
| Card | `NotificationCard` (shared with the centre) | `AlertCard` |
| Shadow | one per card, in the delegate wrapper | one per card, inside `AlertCard` |
| Open/close | immediate (no animation yet) | height collapse, owned by `AlertCard` |

Why toasts do not simply become `AlertService` alerts: the registry takes one static `Component`
per key at startup and revives an existing key rather than stacking duplicates, whereas toasts are
N simultaneous cards whose content and lifetime belong to the notification server. They borrow the
*region and the behaviour*, not the service.

**The alert subsystem is well separated and should not be restructured.** `AlertService` owns a
priority-sorted `ListModel` and knows nothing about card content; each of the 30 alerts in
`modules/alerts/views/` owns its own trigger logic and registers a `Component` with
`AlertService.register(key, view, priority)`; `AlertStack` owns arrangement; `AlertCard` owns the
shell (background, open/close animation, lifespan, gestures). Adding an alert touches two files and
nothing else.

---

## 2. Architecture

### Directory map

```
files/quickshell/default/
├── shell.qml                  Scope: Wallpaper, FrameModule, IslandDim, IslandModule,
│                              AlertsModule  (order matters: IslandDim before
│                              IslandModule so the dim is created first)
├── config/Config.qml          Singleton: all shared sizes, colours, durations, pins
├── services/                  50 singletons. State lives here, not in views.
│   ├── IslandService.qml      ** island visibility, view selection, pin, peek, idle **
│   ├── LauncherService.qml    the omni launcher's mode registry, query, selection, results
│   ├── EmojiService.qml       emoji, parsed from Unicode's emoji-test.txt (see below)
│   ├── CalculatorService.qml  arithmetic — a real parser, deliberately not eval()
│   ├── DictionaryService.qml  definitions from `wn`, plus the fuzzy match over WordNet's headwords
│   ├── CommandService.qml     $PATH executables (cached per session) + running commands
│   ├── WindowsService.qml     open windows from Hyprland, focus-order first
│   ├── ClipboardService.qml   wl-copy; shared by the emoji and calculator modes
│   ├── AlertService.qml       alert registry + priority model + lifecycle
│   ├── TooltipService.qml     the one active tooltip request (one cursor -> one tooltip)
│   ├── RecorderService.qml    the island's capture session; owns the recording-view rule
│   ├── TogglesService.qml     night light, always-awake, dark theme, power profile
│   ├── RadioService.qml       airplane mode + the radio gestures it rules over
│   ├── ControlService.qml     the control centre's one piece of state: which
│   │                          slider has its device list expanded
│   ├── NotificationService.qml  notification server, toasts, panel, DND
│   ├── SystemStats.qml        system metrics; `active` gated by IslandModule (island open)
│   └── ...                    Battery, Volume, Network, Bluetooth, Media, Workspaces, ...
└── modules/
    ├── island/
    │   ├── IslandModule.qml   ** The whole main island. See §2.2 **
    │   ├── IslandDim.qml      full-screen dim backdrop, only while pinned
    │   ├── IslandDebug.qml    read-only runtime introspection over IPC. See §9
    │   ├── OverlayLayer.qml   the one tooltip bubble, above the panel and outside its clip
    │   ├── views/             DefaultView, StatusView, WorkspacesView, ApplicationsView,
    │   │                      MediaView, SpeechView, AgentView (the assistant,
    │   │                      reached from the control centre's header),
    │   │                      LauncherView + LauncherRow (the omni launcher),
    │   │                      MenuView (an icon's menu: a tray item's DBus
    │   │                      menu, or a pinned app's desktop actions),
    │   │                      ControlView + ControlToggle / ControlSlider /
    │   │                      ControlDeviceList / ControlGroupView
    │   │                      (the control centre, both its levels),
    │   │                      ClockView + ClockTabs / ClockBarActions (its bar)
    │   │                      + ClockCalendar / ClockWeather / ClockPomodoro /
    │   │                      ClockTimer / ClockWorld / ClockAlarms /
    │   │                      ClockTasks / ClockNotes (its eight views)
    │   │                      RecordingView (what cell 0 holds while a
    │   │                      capture runs — see §"A capture takes the
    │   │                      island's home position")
    │   └── indicators/        the six compact widgets inside DefaultView
    ├── alerts/
    │   ├── AlertsModule.qml   instantiates all 30 alert views, suppresses pushes for 8s at startup
    │   ├── AlertStack.qml     arrangement + alert IPC (dismiss/clear/list)
    │   ├── AlertCard.qml      card shell: bg, shadow, grow/collapse, expiry, swipe-to-dismiss
    │   └── views/             30 self-contained alerts
    ├── notifications/         NotificationView (centre host), NotificationToast (floating stack),
    │                          NotificationPanel (centre chrome + header), NotificationGroup,
    │                          NotificationCard, CountBadge, AppTile
    ├── common/                Icon, AppIcon, IconButton, ToggleButton, ButtonSurface,
    │                          HoldToConfirmButton, Tooltip, TooltipRows, Gauge, GaugeLabel,
    │                          MetricGauge, LevelCard, StateCard
    ├── frame/FrameModule.qml  decorative screen border; `mask: Region {}` so it takes no input
    ├── wallpaper/             unrelated to the island
```

`launcher/` is gone: the launcher used to be `LauncherModule.qml`, a full-screen window of its
own with a dimmed backdrop and its own `launcher` IPC target. It is now a view inside the island
(`views/LauncherView.qml`), so the island morphs into it rather than a second window appearing
over everything. The IPC target kept its name, so the keybinds did not change.

### 2.2 — Inside `IslandModule.qml`

One `PanelWindow`, ~2010 lines. Read it as seven concerns that share one file (line
numbers are a guide, not a contract — re-grep if they look stale):

| Lines (approx.) | Concern |
|---|---|
| 17–205 | Geometry: active-slot metrics, panel/window sizing, `stacksTop` and the stack positions |
| 207–750 | The keyboard navigation ring: target collection, focus memory, key handling, long-press |
| 752–873 | Window setup: anchors, `implicitHeight`, layer, keyboard focus, `mask` |
| 875–919 | `IpcHandler` (target `island`) |
| 921–1033 | `IslandDebug` wiring (`describeState` / `describeSurfaces` callbacks) |
| 1035–1388 | Timers, `Connections` to `IslandService`, and `hoverCatcher` + its gesture surface |
| 1390–1955 | `ViewSlot`, the `pill` and its surfaces, `OverlayLayer` |
| 1957–2012 | The pill's shadow, then the two floating stacks: `NotificationToast`, `AlertStack` |

**Key objects**

- **`hoverCatcher`** (`:956`) — a transparent `Rectangle` with two jobs that should not be one
  object: it defines the window's interactive region (fed to `mask` via `Region { item: ... }`), and
  it carries the island's own gestures (hover-to-open, empty-space tap, scroll-to-cycle). While
  hidden it is a 4px strip at y 0; while open it covers `outerGap + reservedPillHeight`.
  Its gesture surface (scroll, empty-space click) is one unguarded `MouseArea` below the pill.
  Those handlers used to be guarded `enabled: !island.pillOpen` — true for the island's whole
  visible life — which made all of them dead code (DI-018). Do not re-add such a guard.
- **`pill`** (`:1171`) — the panel. Owns position, size, radius, the three-piece background,
  border, an unconditional `clip`, and hosts the content surfaces.
- **`ViewSlot`** (`:1036`) — an inline `component`. One per view. Declares its metrics contract
  and its two axes (`cycleMember`/`overlayActive`/`shown`); translates by
  `distance * (pillHeight + padding)` only while it is actually riding the conveyor.
- **`slotLayer`** (`:1349`) — holds the eight `ViewSlot`s. Pinned to `island.pillHeight`, *not*
  `anchors.fill`, so its content does not drift when the pill grows past it.
- **`mediaView` / `notificationView`** — the other two surfaces, `anchors.fill: parent` on the
  pill, permanently instantiated. Each declares a readonly `active` property and binds
  `visible: active || opacity > 0.001`, so a faded-out surface leaves the scene. **This used to be
  the single largest source of bugs in the island (DI-008); do not reintroduce opacity-only
  hiding — see §6 pitfall 1.**
- **`selectionRing`** (`:1527`) — the keyboard focus ring, deliberately inside the pill so it is
  clipped with the control it outlines.
- **`overlayLayer`** (`:1572`) — the tooltip bubble: a sibling *above* the pill, outside its clip.
- **`pillShadow`** (`:1593`) — a `RectangularShadow` mirroring the pill's geometry at `z: -1`.

### Communication pathways

```
Hyprland / D-Bus / sysfs
        │
        v
   services/*  (singletons; the only owners of real state)
        │  property bindings + signals
        v
   IslandService  ──── derived `view` string + flags ────> IslandModule
        ^                                                      │
        │  function calls (show/hide/cycle/peek/interact)       │ reads
        └──────────── views, indicators, IPC ───────────────────┘

   quickshell ipc call <target> <fn>  ──> IpcHandler in whichever component owns it
```

There are **60 IPC targets** across the shell. The island's own is `island`; alerts use `alerts`
plus one `alert-*` target per alert; several `*-sim` targets exist purely to simulate hardware
state for testing (`network-sim`, `bluetooth-sim`, `lid-sim`, `battery-sim`, `display-sim`,
`critical-sim`). **These simulators are the best way to exercise alert behaviour** —
`quickshell -c default ipc show` lists everything.

---

## 3. Rendering and layout

### The window

```qml
anchors.top: true
visible: true            // ALWAYS mapped, so the hover strip can catch the cursor while hidden
implicitWidth: 640       // maxWidth
exclusionMode: ExclusionMode.Ignore
WlrLayershell.layer: WlrLayer.Overlay
mask: Region { Region { item: hoverCatcher }
               Region { item: toastStack }
               Region { item: alertStack } }
```

The window is **never** sized to the pill. Its height reserves the worst case of every state up
front, because resizing a Wayland layer surface forces a buffer resync with the compositor and
visibly stutters everything the window draws. Two properties carry that:

- `panelReservedHeight = max(reservedPillHeight, notificationSurfaceHeight)` — what the panel holds.
- `stacksTop = outerGap + panelReservedHeight + alertGap` — **the single source of truth** for
  where the floating stacks begin once the island is open. `toastStackTop` and `alertStackTop`
  derive from it (toasts first, alerts below), and both the window height and each stack's `y`
  measure from those, so they cannot disagree. Deriving them separately is what caused
  DI-003/DI-010.
- `stacksLift` — how far the stacks slide *up* into the island's spot while it is closed. The
  stacks' `y` is `stackTop - stacksLift`; the window reserves from `stackTop` alone, which is
  always the lower position, so opening the island cannot resize the surface (DI-041).

Two rules for the height terms:

- Each stack contributes **only while it has cards**. An empty stack still has a top, and adding
  `shadowRoom` to it reserved 40px for cards that did not exist — enough to resize the surface by
  12px every time the notification centre opened (DI-041).
- `stackTop(top, height)` clamps a stack so it stays on screen. With the centre at full height
  there is only room for about one card beneath it.

`implicitHeight` is clamped to `screenHeight` as a guard.

Measured reference geometry (1366x768, scale 1): window **640x708**, constant across every state —
closed, the centre open, the centre closed, toasts up — at screen x 363. Pill 200x36 at window
(220,8) on the default view; 200x9 at (220,-9) as the closed notch; 426x58 at (107,8) on the status
view; 428x660 at (107,8) with the notification centre open. Toast stack 344 wide at window x 148,
y 8 with the island closed and y 56 with it open. (It was 364 at x 138 before the cards took the
control centre's width — `Config.cardWidth`.)

`mask` is the **input region only**; it does not clip rendering. It was measured correct — do not
"fix" it (DI-019).

### How the pill is sized

```
pill.width  = notificationOpen? Config.notificationPanelWidth
            : mediaExpanded?    mediaView.implicitWidth
            : activeSlotWidth + pillHorizontalPadding*2
pill.height = notificationOpen? Config.notificationPanelHeight
            : mediaExpanded?    mediaView.implicitHeight
            : pillHeight                  // = activeSlotHeight, or compactPillHeight
```

**Size comes from the ACTIVE slot, resolved when the view changes** — never derived from the
animated conveyor. Each slot contributes `active ? value : 0` and the panel takes a `Math.max`,
which picks out the one active slot:

```qml
// on ViewSlot — the metrics contract. Defaults suit the compact views; a view
// with its own needs declares them at its slot, so the panel never has to
// know about any particular view (DI-017).
property real contentHeight: island.compactPillHeight
property real horizontalPadding: island.padding
property real verticalPadding: 0
```

The old form was `max(over slots: |distance| < 1 ? implicitWidth : 0)` — a step function of an
animated value, so the width target only became correct when the slide *finished* and the panel
then animated again from there. That is why shrinking took twice as long as growing and stood still
for the first half (DI-004). Mid-slide content is contained by the clip instead.

Measured settled `implicitWidth` per view: default 188, workspaces 284, applications 204, actions
402, status 414, speech 224, media 400 — panels 200/296/216/414/426 with padding.

### The background

Three pieces, not one `Rectangle`: `topCap` (rounded top, flat bottom), `middleFill` (sharp), and
`bottomCap` (rounded bottom, flat top) that slides down as the pill grows, plus `pillBorder` tracing
the real outline. Each cap is a clipped window onto a full pill twice its own height, so Qt's
"radius cannot exceed half the smaller dimension" clamp never kicks in.

**Keep this.** A single rounded `Rectangle` reads as an oval while width and height animate
together; the decomposition keeps the top corners planted and only moves the bottom ones.

### Clipping

```qml
clip: true   // unconditional, and must stay that way
```

The panel always clips. **Rule for new work: never add anything to the pill that needs to draw
outside it.** If it must escape, it belongs in `OverlayLayer`, not in the panel.

This used to be conditional — `MetricGauge` kept its tooltip bubble as a child of the gauge,
positioned below the pill, so the pill switched `clip` off for the whole time the status view was
active in order to let it show. With containment gone, the outgoing view (parked +128px down,
fading over 250ms) was plainly visible under the panel on every entry: that was DI-001. An earlier
attempt tied `clip` to the aggregate hover state instead, which re-clipped the instant hover was
lost and swallowed the tooltip. Phase 3 removed the trade-off by moving annotation out of the
panel.

### The one-visible-surface invariant

The pill hosts three mutually exclusive surfaces — the view conveyor (`slotLayer`), the expanded
media card (`mediaView`) and the notification surface (`notificationView`). **At most one may be
`visible` at a time**, apart from the brief cross-fade when one replaces another.

Each declares:

```qml
readonly property bool active: /* is this the surface that owns the pill? */
visible: active || opacity > 0.001
```

`active` keeps the surface in the scene for the whole of a fade-in, so it is never missing for a
frame; the opacity term keeps it there for the rest of a fade-out and drops it once it is genuinely
invisible. `notificationView` has no single opacity of its own (its panel child owns the fade), so
it watches `notificationOpen || notificationSurfaceHeight > 0` instead — the held reserved height
already spans the close morph.

The toast stack is **not** part of this invariant: it is not a pill surface. It is a sibling of the
pill, always in the scene, and visible whenever a toast is up regardless of what the pill is doing.

Assert it at any time with:

```sh
node scripts/island-probe.js surfaces
```

It checks `visible` and **not** `enabled`, deliberately: see §6 pitfall 1.

### Responding to content changes

Views are never destroyed; all eight `ViewSlot`s plus `MediaView` and `NotificationView` are
instantiated at all times — only their visibility changes. "Switching views" moves them, fades them,
and changes which one is `enabled` and `visible`. Content-driven sizes (the media card) propagate
up through `implicitHeight` into the pill and, via `maxPillHeight`, into the window height. The
toast stack's own height reaches the window through `toastStackHeight` instead, since it is not in
the pill.

---

## 4. State and transitions

### `IslandService` (22 properties, 4 timers)

| Property | Meaning |
|---|---|
| `shown` | the island is open (hover, keybind, peek or force) |
| `pinned` | opened indefinitely via Super+I; also set by critical windows |
| `criticalOpen` | the pin was automatic (a critical window) — excluded from dim + keyboard |
| `forceVisible` | a notification surface needs the island up; no pin, no keyboard, no dim |
| `hovered` | the cursor is over the island (written by `IslandModule.updateHover()`) |
| `peeked` | a transient view shown for `peekDelay` ms; wins over everything |
| `peekOpened` | the island was opened *by* a peek, so it hides again when the peek ends |
| `viewIndex` | position in `views` |
| `statusOpen` | the status overlay is up |
| `mediaExpanded` | the pill is morphed into the media card |
| `heldOpen` | a speech session is holding the island open on the speech view |
| `ControlService.group` | which group of actions the control centre has opened as its second level |
| `trayOpen` | the applications view is showing the tray instead of pins; a swap inside the view, not a level in `back()` — only its chevron toggles it |
| `menuKind` | which menu the pill is showing: `"tray"`, `"app"`, or `""` for none |
| `menuTarget` | what it belongs to: a `StatusNotifierItem`, or a `DesktopEntry` |
| `menuPath` | submenu trail inside a tray menu, as `QsMenuHandle`s; `[]` is its root |
| `controlOpen` | the control centre (quick settings) owns the pill |
| `clockOpen` | the clock panel (calendar, weather, pomodoro, timer, world clocks, alarms, tasks, notes) owns the pill |
| `agentOpen` | the assistant owns the pill. Reached from the control centre's header; no backend behind it yet |
| `scrollDirection` | coalesced wheel direction, applied when the gesture settles |

**The derived view** — one string resolving a priority chain (`IslandService.view`):

```
launcherOpen ("launcher")  >  menuOpen ("menu")  >  controlOpen ("control")
  >  clockOpen ("clock")  >  agentOpen ("agent")  >  peeked  >  statusOpen ("status")
  >  heldOpen ("speech")  >  views[viewIndex]
```

The launcher, an icon's menu, the control centre, the clock panel and the assistant are the five
surfaces that outrank a peek, and for the same reason: the user is typing into one, clicking down
the second, dragging a slider in the third and scrolling between views in the fourth — and will be
typing into the fifth — so an arriving notification must not swap the surface out mid-gesture.
`peek()` drops a peek taken while any of them is up rather than letting it surface later.

`views` is `["default", "applications", "workspaces"]` — three views of *status*, i.e. what the
machine is doing. Everything you can do *to* it is one surface away, in the control centre. There
used to be a fourth, `"actions"`, and a `recordingView` that parked the whole island on a recording's
submenu while one ran; both are gone — see §"The control centre".

**Cell 0 is `"recording"` instead of `"default"` while `RecorderService.recording`** — the one place
the list is not a constant. A capture is the state with the real cost attached to not noticing it,
so the island's home position holds the elapsed time while one runs, and hands the cell straight
back when it stops. See §"A capture takes the island's home position".

**Two further booleans override the pill's content entirely and are *not* in that chain:**
`mediaExpanded` and `NotificationService.panelOpen`. (`NotificationService.toastActive` used to be
a third — it no longer touches the pill at all, see DI-041.)

So "what the island shows" is really two orthogonal axes (*which cycle view* and *which surface
occupies the pill*) stored as one string plus two booleans across two singletons. Overlay views
(status, speech, recording) are smuggled into the string axis and then need special cases in
`ViewSlot.distance` to stop them behaving like conveyor steps. Expect that to be the reason a
view-related change behaves oddly.

Timers: `idle` (3000ms, hides an unpinned, unhovered island), `revert` (ends a peek),
`scrollDebounce` (100ms, coalesces one wheel gesture into one action), `resetView`
(`animationDuration + 20`, resets to the default view *after* the close animation so the swap is
never seen).

### The conveyor

Views ride a vertical conveyor:

- `conveyorTarget` (int) — the settled position in cycle steps, kept **unwrapped** so consecutive
  cycles never jump. `onViewChanged` advances it by the shortest signed step count.
- `conveyor` (real) — follows `conveyorTarget` through a `Behavior`, `enabled: IslandService.shown`
  so changes made while hidden snap instead of sliding.
- `ViewSlot.distance` — signed distance from the active view, wrapping at ±length/2 so the one slot
  that teleports across the seam always does so outside the visible range.
- Position comes from `transform: Translate { y: distance * (pillHeight + padding) }`, with
  **no `Behavior`** — motion is supposed to come entirely from `conveyor`'s own animation.

**Two axes, stated explicitly on `ViewSlot`** — read these before touching view transitions:

- `cycleMember` — is this slot part of `IslandService.views` (the scroll cycle)?
- `overlayActive` — does an overlay (status, speech, a recording submenu) own the panel right now?
- `shown` — should this slot be on screen? True for the active slot, and for a cycle member
  mid-slide, because its neighbour is passing it.
- `distance` — a conveyor **position** and nothing else. Overlays, and cycle members while an
  overlay is up, sit at 0 and cross-fade.

`distance` used to return a position of `2` to mean "not shown", which snapped the outgoing view
128px down while its opacity eased out over 250ms — position and opacity disagreeing, which made
overlay swaps pop and was two of DI-001's three mechanisms. **Do not reintroduce a sentinel
position to mean "hidden".** Visibility is `shown`; position is `distance`.

A faded-out slot also leaves the scene (`visible: opacity > 0.001`), because an overlay-hidden slot
now sits at distance 0 *inside* the panel's clip and would otherwise stay in the input path.

### Pinning and visibility

| Opened by | `shown` | `committed` | `keyboardFirst` | dim | hides when |
|---|---|---|---|---|---|
| hover the top edge | — (notch only) | — | — | — | with the cursor |
| clicking the notch | ✓ | ✓ | — | ✓ | Escape, Super+I, or a backdrop click |
| Super+I | ✓ | ✓ | ✓ | ✓ | Escape, Super+I, or a backdrop click |
| peek | ✓ | — | — | — | when the peek ends, unless hovered/interacted |
| notification (`forceVisible`) | ✓ | — | — | — | when the surface clears |
| speech (`heldOpen`) | ✓ | — | — | — | when the session ends |
| critical window | ✓ | ✓ | — | — | when the window resolves |

**Three states, and the island only opens when asked.** Hover reveals a notch; clicking it opens
the island. There are no modes to switch between.

- **Hover the top edge** = a **notch**, nothing more. The notch **is the pill**, at its smallest:
  `island.closedWidth` x `Config.notchHeight`, flush with the screen edge. Clicking it animates one
  object down and open rather than cross-fading two (DI-032), which is why the geometry `Behavior`s
  are unconditional and `slotLayer.active` requires `IslandService.shown`. No
  dim, no keyboard, no content the user did not ask for. `notchVisible` is `!shown && hovered`.
- **Clicking the notch** = open, committed, dimmed. The click is also what makes the compositor
  grant focus, so the keyboard *and* the pointer are both live from then on and Escape closes.
  `OnDemand` must therefore already be set **while the notch shows** — if the surface is still
  `None` when that click lands, the grant never happens.
- **Clicking anything in an already-open island** also commits it (a peek or notification can put
  the island up uncommitted).
- **Super+I** = committed, keyboard-first. Takes `Exclusive` focus so the arrow keys work with no
  click to grant them, then **steps down to `OnDemand` one transition later** (`focusSettled`),
  which keeps the keyboard it acquired and gives the pointer back.

**Focus is held by re-taking it, not by keeping Exclusive.** This is the part to understand before
changing anything here:

| | |
|---|---|
| `wantsKeyboard` | `committed && !criticalOpen` — a committed island wants the keyboard however it was opened |
| `wantsExclusiveFocus` | `wantsKeyboard && !focusSettled` — Exclusive is a *momentary grab* |
| `focusSettled` | true a transition after focus arrives (→ `OnDemand`); false again whenever focus is lost while `wantsKeyboard` |
| `focusRegain` | the retry loop: **pulses** Exclusive on for `focusGrab` and off for `focusRest`, up to `focusMaxAttempts` |
| `exclusiveWatchdog` | releases Exclusive unconditionally after `focusGrab * 3` — the one guarantee that the island can always be clicked out of |

Why it has to work this way, from two measurements that pull in opposite directions:

- **Holding `Exclusive` suppresses pointer delivery for the whole client** — not just this surface.
  That is what stopped the dim backdrop ever receiving a click (DI-005, DI-011, DI-031).
- **Under `OnDemand` the compositor may reassign keyboard focus freely**, and a workspace switch
  does exactly that: it focuses the new workspace's window and the island silently stops receiving
  keys, permanently (DI-033).

So neither value works as a steady state. Exclusive is asserted only to *acquire* focus and released
as soon as focus is in hand; if something later takes it, it is asserted again. Steady state is
`OnDemand`, so the pointer and the backdrop work.

**And the acquire has to give up.** `focusRegain` used to be a one-shot: it asked once, and if the
compositor did not answer, nothing ever asked again — because the only two things that arm it are
`wantsKeyboard` going true and `keyboardActive` going *false*, and the second never fires for an
island that was never granted focus in the first place. Exclusive then stayed asserted for the whole
open, which does not merely leave the island deaf: it suppresses pointer delivery client-wide, so
the backdrop stops taking clicks too. **Open, deaf, and unclickable — no Escape, no click-away.**
That is the worst state this surface can be in, and it was one refused request away at all times.

Measured: the request is refused reliably in the seconds after a config reload, while the surface is
being recreated under it, and granted first time in steady state. So the fix is not to ask harder.

- **Exclusive is pulsed, not held.** Each attempt asserts it for `focusGrab` (350ms) and then stands
  back down to OnDemand for `focusRest` (500ms). The pointer is live for most of every second the
  island is trying, so the backdrop keeps working throughout — and a click under OnDemand is itself
  a focus grant, which makes the rest window useful rather than merely harmless.
- **It stops after six attempts** and leaves the surface on OnDemand, with one line in the log. A
  degraded island you can click out of beats a perfect one you cannot.
- **A click on the island re-arms it.** The user has just said, with a pointer, that they are using
  this island — which is the condition the loop gave up on.
- **`exclusiveWatchdog` is the belt to that braces**, and deliberately independent of the loop: the
  loop reasons about *why* focus is missing and can be wrong, or be stopped by something that forgot
  to re-arm it. The watchdog only watches the clock on the single state that can lock the user out,
  and releases it.

**Do not "simplify" this to a fixed `keyboardFocus` value.** Both fixed values have been tried and
each breaks one half of the island.

`OnDemand` giving both at once is measured, not assumed (DI-025). An earlier design assumed they
were mutually exclusive and built two modes plus Super+Tab around it; that was wrong.

**The dim means: you deliberately opened this.** It reads `IslandService.committed`.

**Clicking the backdrop dismisses the island in every committed state**, because no state holds
`Exclusive` for longer than it takes to acquire focus.

It used to read observed focus (`keyboardHeld`), which was the honest signal while an unfocused
*open* island could exist — but focus is not **stable**: it can drop and return across a view
change, and a workspace-switch peek under an open island made the backdrop visibly blink (DI-027).
`committed` is state this shell owns and only changes when the user asks.

It is still honest, because committing is only reachable by clicking the island or pressing Super+I,
both of which hand over the keyboard. `criticalOpen` is the exception and is excluded: it commits
automatically, never holds focus, and so must never dim.

The **selection ring** still reads observed focus (`keyboardActive` = `keyHandler.activeFocus`),
because it promises something narrower — that the arrow keys will work right now. Each reads what it
actually means; **do not collapse them into one flag.**

`criticalOpen` needs no exclusions: an automatic open commits with `keyboardFirst: false`, so it
never takes the keyboard and therefore never dims.

### Transitions

There is **no transition lifecycle**. Nothing signals "a transition started/finished". Six timers
guess it from `Config.animationDuration + 20`:

```
IslandModule.pillClose        park the pill as a circle after the close fade
IslandModule.mediaCollapse    release the media card's reserved height
IslandDim.hideTimer           unmap the backdrop after its fade
AlertCard.removeTimer         remove the card after its close animation
NotificationView.heightHold   release the reserved surface height
IslandService.resetView       reset to the default view after hiding
```

Plus **9** `Qt.callLater` deferrals in `IslandModule.qml` (letting bindings settle before rebuilding
the keyboard ring) and **4** files carrying manual `layoutTick`/`notificationTick` counters to force
non-reactive expressions (`mapToItem`, `repeater.itemAt`) to re-evaluate. See DI-014.

Two flags exist purely to keep animations out of the open/close fade:

- `pillOpen` — geometry stays at the open size until the close fade finishes, then snaps to the
  12px parked circle while invisible. **True for the island's entire visible life** — several
  `enabled: !pillOpen` guards depend on this and are consequently always off (DI-018).
- `animatePillWidth` — set `false` on open, then `true` via `Qt.callLater`, so the first frame snaps
  to the opening view's width instead of morphing.

---

## 5. Interaction

### Hover

Two reporters feed one aggregate:

```qml
function updateHover() {
    IslandService.hovered = pillHover.hovered || catcherHover.hovered;
}
```

`catcherHover` is `enabled: !island.pillOpen` (so it only works while closed); `pillHover` covers
the pill. Either one holds the island open, so moving from the strip onto the pill never starts the
idle countdown.

**Hover is single-winner.** A `MouseArea` with `hoverEnabled: true` *consumes* the hover event, so
items beneath it never see it. A `HoverHandler` does not consume — but it sets `acceptHoverEvents`
on its **parent item**, so attaching one to a new full-size `Item` layered over other content blocks
them just as effectively (this was measured the hard way; see DI-006's note on the accidental probe).

One live consequence:

- The shared `Tooltip`'s own full-size `MouseArea` steals hover from the control it annotates, so
  host hover tints and `cursorShape` never engage. **DI-009, still open** (phase 3). Tooltips
  themselves fire reliably; it is the host's own hover feedback that is suppressed.

Historically there was a second, worse one: the hidden `MediaView`'s transport `MouseArea`s owned
hover across the pill's **right half** in every view (DI-008). Fixed in phase 1 by the
one-visible-surface invariant above. If a control stops responding, check that invariant first.

### Clicks, scroll, gestures

- Controls handle their own clicks (`IconButton`, `ToggleButton`, `ButtonSurface`, raw `MouseArea`s
  for pins/workspaces/tray items).
- `StatusView` has a root `TapHandler { gesturePolicy: ReleaseWithinBounds }` to consume clicks on
  the meters so they never fall through to the backdrop dismissal.
- **Scroll direction is per device.** The wheel and the touchpad are configured with different
  natural-scroll settings (`input:natural_scroll = false`, `input:touchpad:natural_scroll = true`),
  but the compositor applies those before the event reaches the island, so the sign already follows
  the scroll direction on both. The handler detects high-resolution scrolling (a touchpad populates
  `pixelDelta` and reports partial 120-unit notches) only to select which device's invert escape
  hatch applies; `Config.scrollInvertCycleTouchpad` and `Config.scrollInvertCycle` both default to
  `false`. Inverting the touchpad as well double-inverts its natural scrolling (DI-024 follow-up).
  QML's `WheelEvent` does not expose the device, so that heuristic is the only discriminator
  available. `islandDebug geom`'s `.scroll.lastWheel` shows the last event and which device it was
  attributed to.
- **Anything that scrolls by whole units measures travel, never events** —
  `modules/common/WheelStepper.qml`. One wheel event *is* one notch, so acting per event is right
  for a wheel and useless on a touchpad, where a swipe is dozens of small `pixelDelta`s: one gesture
  paged the control centre's grid to its far end, ran an icon's menu past its last row, and took a
  slider from silent to full. The stepper accumulates the deltas and emits one step per
  `Config.scrollStepPixels` of travel (`scrollPageStepPixels` for a page-sized move), rounds what
  the gesture ends on so a flick is still one step, and forgets the remainder after
  `Config.scrollSettleDelay` so the next swipe does not start part-way. A wheel notch is one unit by
  definition, so wheel behaviour is unchanged. Declare it inside the wheel `MouseArea`, hand it the
  event (`onWheel: wheel => stepper.take(wheel)`) and act in `onStepped`. The island's own view
  cycle is the one scroller that does not use it: it coalesces a whole gesture into *one* action
  through `IslandService.cycleScroll`, because one flick must never cross two views.
- **A deliberate interaction commits the island.** `IslandService.interact()` calls
  `commitFromPointer()`, and every control's click handler and the scroll gesture already route
  through `interact()` — so "use it and it stays" needs no per-control wiring. If you add a control,
  calling `interact()` is all it takes.
- **Committing also adopts a peek.** `commit()` calls `adoptPeek()`, which promotes the peeked view
  to the real one and stops the revert timer. Without it, committing an island that a workspace
  switch had peeked open left `peekOpened` set and the peek's own timer hid it a second later
  (DI-028).
- **An overlay surface must be in `ViewSlot.overlayActive`, or it only *looks* like it owns the
  pill.** That list is what tells a cycle slot to stop being shown; a surface missing from it is
  drawn *over* the default view while that view keeps rendering and keeps taking clicks. Reported
  and fixed for the clock panel, and it is the cheapest possible mistake to make when adding an
  overlay — the one-visible-surface invariant is asserted on `visible` and nothing else (R-A1), so
  nothing complains.
- **A surface that owns the pill owns its background and its scrolling.** `hoverCatcher`'s gesture
  `MouseArea` sits below the pill and handles the island's *empty space* — a click dismisses, a
  wheel cycles. Both return early while `notificationOpen`, because the notification centre's
  background is content, not empty space: clicking a gap between cards used to dismiss the island
  and scrolling a short list used to close the panel (DI-036). The media card is deliberately
  excluded — folding it by clicking its empty space, and collapsing it by scrolling, are intended.
- **If QML needs to call a service function, declare it on the singleton** and let the
  `IpcHandler` delegate to it. A `function` inside an `IpcHandler { }` block is a method of *the
  handler*, not of the enclosing `Singleton` — so `SomeService.doThing()` from QML is a TypeError.
  Three island buttons were silently dead for exactly this reason (DI-034).
- **`hoverCatcher`'s geometry *is* the window's Wayland input region.** It must cover whatever the
  panel currently shows, which is why it measures from `panelReservedHeight` and not
  `reservedPillHeight` — the latter does not know about notification surfaces, and with the
  notification centre up the region was 428x44 against a 428x420 panel, so most clicks in it fell
  through to the backdrop and dismissed the island (DI-030). **If you add a taller surface, make
  sure `panelReservedHeight` accounts for it.**
- **Scroll and empty-space clicks** are one unguarded `MouseArea` on `hoverCatcher`, below the
  pill. Scrolling cycles views (or backs out of a submenu); clicking empty space collapses the
  media card, or dismisses the island in keyboard mode. It is a `MouseArea` and not a
  `TapHandler` on purpose: a `MouseArea` only receives a press that no item above it accepted,
  which is exactly "empty space". A `TapHandler` takes a passive grab and would fire *alongside*
  the control under the cursor — clicking a button in keyboard mode would also dismiss the island.
  All of this was dead code until phase 6, guarded `enabled: !island.pillOpen` (DI-018).
- `AlertCard` carries its own `TapHandler`s (left and right dismiss), a `DragHandler` for
  swipe-to-fling, and a `HoverHandler` that pauses expiry.
- `NotificationCard` implements swipe-to-dismiss with a raw `MouseArea` and scene-mapped deltas,
  declared *before* its content so header buttons still get their own clicks.

### Tooltips

One implementation, three parts:

```
Tooltip (modules/common)      zero-sized; a HoverHandler attached to its HOST
      |  request/release
      v
TooltipService (singleton)    the ONE active request: source item, text or content, margin
      |
      v
OverlayLayer (modules/island) the ONE bubble, sibling of the panel at z:5, enabled: false
```

Declared at a call site exactly as before:

```qml
IconButton {
    onClicked: ...
    Tooltip { text: "Power" }
}
```

Properties: `text`, `content` (a `Component` for rich tooltips), `showDelay` (500ms default; `0`
publishes synchronously), `hideDelay` (200ms grace), `margin`, `active`.

For a rich tooltip use **`TooltipRows`** — an accented title over a two-column key/value grid,
shared by the status meters and the status indicator's system overview:

```qml
Tooltip { content: overview }

Component {
    id: overview
    TooltipRows {
        title: "System"
        accent: Qt.alpha(Config.foregroundColor, 0.85)
        rows: [{ k: "CPU", v: "23%" }, { k: "GPU", v: gpuPresent ? "11%" : "" }]
    }
}
```

A row whose `v` is empty is dropped, so callers can list optional hardware unconditionally instead
of building the array conditionally.

The bubble pads its label by 12/8 for plain text and 14/12 for rich content (`OverlayLayer`).

**Three things here are deliberate. Do not "tidy" them:**

1. **`Tooltip` is zero-sized and draws nothing.** It used to fill its host with a hover-only
   `MouseArea` at `z: 1`, which silently stole hover from the control it annotated — host tints and
   `cursorShape` never engaged, and declaration order decided which of the two won (DI-009).
2. **The `HoverHandler` is attached to the host imperatively, in `Component.onCompleted`.** A
   declarative `parent: root.host` binding never fires (`root.parent` is unset at construction), and
   a host-sized item with a local handler blocks the host. Both were measured.
3. **`hideDelay` exists because Qt periodically re-validates hover** for every handler in the
   window — measured as ~100 synthetic samples at a stale position while the cursor sat still — so
   `hovered` can blip false and back true under a stationary cursor. Releasing on the first loss
   restarts the fade on every blip.

Only one tooltip can be wanted at a time (one cursor), which is why a single shared request and a
single bubble are enough. `release()` only clears if the caller still owns the request, so a
control losing hover *after* its neighbour claimed the tooltip cannot cancel the neighbour's
bubble.

**`OverlayLayer` latches the request** (`latchedSource`/`latchedText`/`latchedContent`) and drops
it only once the fade-out has finished. Do not bind the bubble's geometry straight to
`TooltipService`: releasing a tooltip nulls `source` mid-fade, which collapsed the anchor to (0,0)
and left the bubble fading out as a small box at the window's left edge (DI-023). Showing is also
gated on `measured`, so a rich tooltip's unmeasured `Loader` stub is never positioned.

The keyboard selection ring deliberately stays **inside** the panel: it outlines a control that
rides the conveyor, so it must be clipped along with it.

### Keyboard ring (pinned only)

`collectKeyboardItems()` walks the active surface depth-first; anything exposing a `clicked` or
`held` function is a target, and its children are then skipped so a button's inner `MouseArea` is not
collected twice. Opt out of the walk with `property bool keyboardSkip: true` (the media card's seek
track does, so does the tray menu's wheel catcher, and so does the toggle grid's). Left/Right move,
Up/Down cycle views,
Enter/Space activate on *release* (so a held key can become a long press at 650ms),
Shift+Enter = right-click, Ctrl+Enter = middle-click, Escape backs out one level or closes. Focus is
remembered per context in `focusMemory`, keyed by view (or `"actions:<sub>"`, or
`"menu:<kind>:<depth>"`), and dropped when the island closes.

**Up/Down move the ring instead of cycling in an icon's menu, the control centre and the
notification centre** — the ring surfaces that are vertical lists. Nothing is lost by taking the
keys there: cycling is already inert while any surface owns the pill (`IslandService.cycle()`
returns on `morphOpen`). The centre is asked about *before* the clock panel's pager and the view
cycle, because it replaces whatever was showing — paging a panel nobody can see, under a surface
with a list of its own, is the one reading of Up these keys must not have.

**Right-click's keyboard parity is four keys, and every secondary action in the island answers to
them**: Shift+Enter, Shift+Space, the context-menu key, and Shift+F10 for keyboards without one.
They reach `secondaryAction()`, which calls `rightClicked()` on the target if it has one — so a
control with a right-click gesture gets the keyboard for free by declaring that signal
(`IconButton`, `ToggleButton`, the pin and tray slots, `ControlSlider`'s device list). The launcher
is the exception that has to repeat them, because its text field owns the keyboard and never reaches
`handleKey` — it has all of them except Shift+Space, where Space types.

**Everything a target or a view can declare to the ring**, all duck-typed, in keeping with how the
ring discovers its targets at all:

| Declaration | On | Means |
|---|---|---|
| `keyboardSkip: true` | target | not a target, skip the subtree |
| `holdEnabled: false` | target | has `beginHold`/`endHold` but is an ordinary click *this time* |
| `keyboardRadius` | target | the corner the ring should trace |
| `keyboardAdjust(direction)` | target | a continuous control: the arrows move its value *once engaged* |
| `keyboardScroll(direction)` | target | at the edge of a windowed list: scroll the window instead of handing the move on |
| `keyboardSpatial: true` | view root | the arrows mean directions on screen, resolved geometrically |
| `keyboardPageStep(item, dir)` | view root | a sideways move with nothing in its row: page, and answer with the tile that arrives |
| `keyboardReveal(item)` / `keyboardRetarget(item)` | view root | bring a target into view / answer which target now stands where one stood |
| `keyboardOccluded(item)` | view root | the target has scrolled out of the surface's own window: do not draw the ring |

**A hold is duck-typed, so a row that holds only *sometimes* has to say so.** `isHoldItem()` asks
whether a target has `beginHold`/`endHold`, and a press on one arms a hold instead of calling
`primaryAction` — the release only ends it. QML cannot declare a function conditionally, so
`ControlGroupView`'s rows carry the hold machinery on every row and gate the *pointer* on
`row.confirm` in `onPressed`. The keyboard had no such gate and read all of them as holds:
**Enter on the power, screenshot and screen-record option lists did nothing at all**, while the
mouse worked, for as long as those lists existed. `holdEnabled: row.confirm` is the keyboard's
half of the same gate. `!== false`, so a component that is always a hold (`HoldToConfirmButton`)
declares nothing.

**A level swap must leave and enter the ring on *state*, never on the cross-fade.** The ring walks
on `visible`, and the control centre's two levels cross-fade over `durationStandard` — so the
outgoing level is still `visible` for 250ms after it is gone, and the incoming one, whose opacity
is animating up from 0, is *not* visible on the frame it is asked for. A walk triggered by the
level opening therefore collected the page that was leaving and nothing of the list arriving, and
the selection sat on a control behind the list. Measured on a device list: the ring held the
hidden page's fifteen controls, Enter activated one of them, and it corrected only when
`selectionSettle` finally fired — 270ms later at best, and seventeen seconds later in one Wi-Fi
run, because every `ringContents` change restarts that timer. The fix is on both sides and neither
touches the fade: the first level takes `keyboardSkip: root.detailOpen`, and each second level
takes `visible: <its state> || opacity > 0.001`. `selectionSettle` stays as the backstop it was
meant to be rather than the thing correctness depends on.

**Arrow keys mean directions on screen, not steps through the collection** — on a surface that says
`keyboardSpatial`. The control centre is the only one: its tiles are a 2-column grid, so walking it
in written order sent Down from the first tile to the second, *the one to its right*, and Right from
there back to the left of the row below. `IslandModule.moveSpatial()` instead maps every ring target
into the pill and takes the nearest one lying in the direction pressed, in two passes:

1. targets that also **overlap the source on the other axis** — same row sideways, same column
   vertically. The overlap test is what keeps Right on a top-row tile from leaving the grid for the
   power button in the corner: it is to the right, but it is not in that row.
2. vertical moves only, if the first pass found nothing: the nearest in that direction with the
   overlap requirement dropped, so Up from the bottom-left tile still reaches the power button.
   Deliberately not done sideways — the nearest thing right of the grid's bottom row is a mute
   toggle two rows down, and jumping there is the jank this removes. A sideways move with nothing in
   its row asks `keyboardPageStep()` instead.

An edge holds still rather than wrapping; Tab still walks everything in order. **Paging the grid
from the keyboard is not a special case anywhere**: off-page tiles are in the ring and this reads
their mapped positions, so the tile to the right of the last column really *is* the next page's
first column, one page-width away — and `revealSelection()` then pages the grid to show what the
ring selected. `keyboardPageStep()` only covers the rows a short last page does not have (thirteen
tiles over three pages of six), which is what makes Right past the last column turn the page from
any row. Verified against `islandDebug ring` with each page showing, rather than by pressing keys.

**A continuous control is stepped into with Enter, not landed on.** A target exposing
`keyboardAdjust(direction)` takes all four arrows — but only while `island.engaged`, i.e. while it
is both the selection and the item Enter was last pressed on. Enter steps in, Enter or Escape steps
out, a second action (Shift/Ctrl+Enter) hands the keys back, and any ring move disengages by
construction (`engaged` requires `engagedItem === selectedItem`). An engaged control wears a heavier
ring, which is the only sign the mode has; `islandDebug geom`'s `.keyboard.engaged` is the other way
to read it. Claiming the arrows on selection instead was a trap: all four were gone, so there was no
key left to move on with and **Tab was the only way out of the panel**. Nothing is lost by giving
Enter to the mode — a slider's `clicked` ignores the ring's activation on purpose, so Enter on one
did nothing before.

**A windowed list scrolls under the ring rather than ending it.** An icon's menu and a device list
only create items for the rows on screen, so the ring had nothing to walk onto past the window's
edge and wrapped back to the top — which looks exactly like a list that ends there, and left a
seventh audio device or a tenth menu entry with no keyboard route at all. A row at the edge answers
`keyboardScroll(direction)` by scrolling its window one row and reporting `true`; the selection
stays put and the next row arrives under it. A window already at its end returns `false` and the
ring moves on, which at the bottom of a device list is on to the next slider.

**A freely scrolling list reveals instead, and hides the ring when the pointer disagrees.** The
notification centre is the one surface whose content is a `Flickable` rather than a window of fixed
rows, so it answers `keyboardReveal()` by scrolling its `contentY` until the target is clear of the
edge by `revealMargin` (a card taller than the window is top-aligned — no scroll position shows all
of one). That covers every move the keyboard makes. It does not cover the *wheel*: the pill's own
wheel handler steps aside for the centre (DI-036), so a wheel over it scrolls that Flickable
straight past a keyboard selection — and the ring is a child of the pill, not of the Flickable, so
nothing clips it and the outline would simply be drawn across the header. Hence
`keyboardOccluded()`: the panel answers whether its target is still wholly inside the window, the
ring reads that through `island.selectionOccluded`, and `NotificationPanel.scrollY` is what has
`IslandModule` bump `layoutTick` so both re-ask as the list moves.

**A paging view follows the ring, not the other way round.** The control centre's grid keeps all
thirteen tiles in the ring and `keyboardReveal()` pages to whichever one the ring reaches
(§"The control centre"). `keyboardRetarget()` is the same contract in reverse, for when the view's
content moves by itself — a wheel paging the grid under a selected tile answers with the tile now
standing in that cell, so the ring never ends up on something clipped out of sight that Enter would
still activate.

**The ring's corner comes from the target when the target declares one.** A target exposing
`property real keyboardRadius` gets a ring of `keyboardRadius + 3` — the ring is the target's bounds
grown by 3px, so that is the corner concentric with it. Otherwise the radius is guessed as half the
target's smaller dimension, which is right for buttons (round or capsule by construction) and wrong
for anything wide with a modest corner: a 30px-tall menu row got 18 and the outline came back a
capsule around a 10px corner.

**A surface whose rows are rebuilt while it is open must refresh the ring.** `keyboardItems` holds
item references, and a rebuilt `Repeater` destroys them — the ring then has a target that is not
null and has no geometry. `MenuView`'s rows rebuild on every tray layout change and on every
compositor window event, so `IslandModule` watches `menuView.onRowsChanged` and re-walks. The ring
also requires `target.width > 0`, so a stale target hides it rather than drawing a zero-size box.

`selectionRing` re-maps its target via `layoutTick`, because `mapToItem()` is not reactive.

### The omni launcher is the one surface that takes keys as *text*

`LauncherView` holds the keyboard itself, and that makes it the exception to everything above.
`activeViewRoot()` returns `null` while it is open, so there is no ring to walk; the launcher's
own `TextInput` owns focus and handles Up/Down (its list), Enter (activate), Tab/Shift+Tab (cycle
modes), and Backspace/Escape (back — see below).

#### Escape means *back*, never *close*

**The rule: Escape goes back one level whenever there is a level to go back to, and only closes
when there is not.** It holds for the whole island, and the launcher is where it has the most
levels. Anything added to the launcher later must keep it.

The levels, innermost first:

1. **Any mode other than the one the launcher opened in** → back to that one, in a single press.
   `LauncherService.rootMode` records it at open: the mode list after a bare Super tap, the mode
   itself when a keybind opened straight into one (Super+Space into Apps) — which is what keeps
   Escape closing from there instead of detouring through the list first.

   **The modes are siblings, not a stack**, and that is a correction. It was a trail once
   (`modeStack`): every mode change pushed the mode it left, Tab included, so back retraced the
   exact route in. But Tab is how you *look* for a mode — cycling past four of them to reach the
   fifth left four rungs to climb back down, and the route taken is not a place anyone wants
   returned to. One press out of a mode, from however deep the tabbing went.
2. **The launcher at its root, over an island that was already open** → the launcher closes and
   the pill is handed back to the view the island was showing. It does *not* take the island with
   it.
3. **The launcher at its root, having opened the island itself** → the island closes.

`IslandService.launcherOpenedIsland` is what distinguishes 2 from 3, recorded at open time
(before `commit()`, which would otherwise have already made the island visible).

Backspace-on-empty walks the same `goBack()`, deliberately — two keys that both mean "back" must
not disagree about where back is. It stops at step 1 though: it never closes the launcher, because
deleting your way out of the field you are typing in is not what the key means.

Selection survives all of this. `LauncherService.selectionMemory` keeps the selected row per mode
for the life of one launcher session, so moving between modes and coming back does not reset it;
`reset()` clears it on open, so a fresh launcher starts at the top.

#### Activating is not backing out — the two have separate exits

| What happened | Call | Where it lands |
|---|---|---|
| Escape / Backspace / scroll-back | `IslandService.closeLauncher()` via `goBack()` | one level up: previous mode, else the island, else closed |
| An app launched, a command run | `IslandService.finishLauncher()` | the island closes, always |

`finishLauncher()` is the one path that ignores `launcherOpenedIsland`. Backing out returns you to
the island because you are still using it; launching something means you are done with it, and an
island left sitting open over the app that just started is its own small annoyance.

**Every mode's terminal action must use `finishLauncher()`** — running a shell command, inserting
an emoji, focusing a window. Entering a mode is navigation and keeps the launcher open; acting on
a row ends the interaction.

`activateSecondary()` is Shift+Enter and right click. Only shell mode has a genuine second action
(run in a terminal rather than detached); everywhere else it falls through to the primary action,
so the modifier never feels dead.

#### The modes

| Mode | Prefix | Rows | Enter | Backed by |
|---|---|---|---|---|
| Apps | `Space` | desktop entries, prefix matches first | launch | `DesktopEntries` |
| Actions | `/` | action catalogue, flat and searchable | run | `ActionsService` |
| Calculator | `=` | one row: the result, or what is wrong | copy the result | `CalculatorService` |
| Dictionary | `?` | one row per part of speech, then fuzzy “did you mean” rows | open its senses as a page | `DictionaryService` |
| Emoji | `.` | name and keyword matches | copy the glyph | `EmojiService` |
| Shell | `\` | the typed line, then `$PATH` completions | run detached (Shift+Enter: in `Config.terminal`) | `CommandService` |
| Windows | `]` | open windows, most-recently-focused first | focus | `WindowsService` |
| Clipboard | `;` | clipcat history, newest first | promote the clip | `ClipboardService` |
| Theme | `'` | `Config.themes`, each with its own colour swatch | set the theme (stays open) | `ThemeService` |
| Wallpaper | `,` | a Random tile, then the images, three across | set the wallpaper (stays open) | `WallpaperService` |

Each prefix is also the key half of a Hyprland bind — `Super+Space`, `Super+/`, `Super+=`,
`Super+?`, `Super+.`, `Super+\`, `Super+]`, `Super+;`, `Super+,` — so the same key that enters a
mode from the text field opens it directly from the desktop. (Theme has no bind yet; its prefix
works.) Every prefix but the dictionary's is unshifted, because a mode reached in passing should
cost one key; `?` is worth the shift for being the character the question is already written with.

**The dictionary is two surfaces, because a word is two questions of different sizes.** "Noun or
verb here?" is a two-word answer and "what does it mean?" is a paragraph, so the list answers the
first — one 40px row per part of speech, with the sense count and the shared synonyms underneath —
and Enter on a row opens the second: `LauncherService.entryWord`/`entryPos`, rendered by the entry
panel in `LauncherView` as a scrolling page of numbered senses with WordNet's own usage examples.
It was built the other way round first, one row per sense with the gloss as the label, and that
put eight elided sentences on screen where two words were wanted.

**The entry panel is a level, not a mode.** A mode is something you can type your way into, and no
prefix could mean "the noun senses of the word I just typed". So it is not in the registry: it is
the innermost rung of the island's one back stack, and `goBack()` closes it before it looks at the
mode at all — the same Escape, Backspace, right click and backdrop that leave everything else.
Typing closes it too (`setQuery`), because a new query is a new question. Enter inside it copies
the whole entry and finishes, since a page of prose has no selected row for Enter to act on. It
never resizes the island's window: the panel is capped at `Config.launcherEntryHeight`, which is
exactly the height `launcherMaxHeight` already reserves for eight rows (DI-003).

**The search is fuzzy, and `wn` has no part in that.** It knows a headword or nothing, so
"definately" is an empty list to it — and half of what a dictionary is for is the word you cannot
spell. `DictionaryService.lemmas` is WordNet's own 147,000 headwords, read once per session from
the first column of its four index files (`Config.wordnetDictDir`, linked by
`modules/quickshell.nix`), and `suggest()` ranks the typed text against them: prefix,
word-start-in-a-phrase, substring, **one typo** (a substituted letter or two adjacent swapped),
then subsequence either way. The typo bands rank *above* the subsequence ones, and that ordering is
load-bearing — the other way round, "recieve" answered with "protective cover" (which contains
r,e,c,i,e,v,e in order) and left "receive" below the fold. Suggestions are rows of their own
(`kind: "word"`) that put the word in the field rather than looking it up behind your back, so the
correction becomes the query and the ordinary path takes it from there.

**It is also the only mode whose answer arrives after the keystroke that asked for it**, because
it comes from a subprocess (`wn <word> -over`) — so an empty list here has one meaning it has
nowhere else: *not back yet*. `DictionaryService.busy` is what keeps "Looking up “dog”…" on screen
during the quarter second before "No entry for “dog”" would be a lie. Lookups are debounced
(`Config.dictionaryLookupDelay`), cached per word — including the words with no entry, which is
what tells "asked, nothing there" from "not asked yet" — and started by the service *watching* the
mode and the query, never from inside the `results` binding, where a fork would be a side effect
of evaluating a property. `wn`'s exit status is the *number of senses it found*, so nothing reads
it as success: a missing binary is `ToolsService.has("wn")` and a missing database is stderr.

**The theme is a mode and not a control-centre tile**, which is the one mode here that arrived by
leaving somewhere else. A tile cycled three themes and its chevron opened a group restating the same
three, so a fourth meant editing the tile, the group and the service. The list lives in
`Config.themes` now — the file a person edits — and the mode lists whatever is in it, drawing each
theme's own colour as a filled disc with its glyph on top, because a colour scheme is recognised by
looking at it. Picking one keeps the launcher open, like the wallpaper mode: the point of listing six
is trying them against each other, and the thing being judged is the surface the launcher sits on.
ThemeService still only *records* the choice — nothing applies a palette yet — and the shape is
pointed at that: when it becomes real the entries grow palettes and neither the mode nor any view
changes.

**"Random" is a tile in the wallpaper grid, not a button in the corner**, and the move is worth
recording because the first placement had an argument behind it. It sat in the input row's trailing
slot beside the clipboard's clear button, on the reasoning that both act on the *mode* rather than on
any one row, so neither has a row to belong to. That reasoning holds for clearing the clipboard —
there is no clip it is about — and does not hold here: "any of them" is a choice among the
wallpapers, which makes it one of the things being chosen between, so it belongs in the grid of
them, first, where the eye already is. `LauncherService.matchWallpaper` puts it there as a row with
no `image` and a `cellIcon` instead (see `LauncherCell`), activating it calls
`WallpaperService.pickRandom()` and keeps the launcher open like any other pick, and the selection
stays on the tile so Enter rolls again.

**It is the one tile in the grid with a word on it**, and the rule that looks like it breaks is why
it needs one. Every other tile *is* its label — a wallpaper is recognised by looking at it, which is
the whole argument for the grid — and this one has nothing to show, so a bare icon left the first
cell reading as a picture that had failed to load. Icon plus "Random" underneath, at
`Config.launcherCellIconSize` and `launcherCellLabelSize`. It is built through a `Loader`, so an
ordinary cell does not construct an `Icon` with an empty name: that reads `assets/icons/.svg` and
logs a failure for it, once per cell, and that noise is already loud enough (§9).

It is only there while the whole set is showing. With a query typed the grid means "these ones", and
`pickRandom` chooses from every wallpaper there is — a tile that ignores the filter it is sitting
under is a promise the row does not keep.

The tile also broke the opening selection, which is the part to remember: the mode opens with the
keyboard on the wallpaper in use, and that was `WallpaperService.currentIndex` — an index into
`entries` — assigned straight to `selectedIndex`, an index into the *rows*. One tile in front of the
pictures made the two disagree and the mode opened one tile early. `onResultsChanged` now finds the
row by matching `effective` against the rows themselves, and `currentIndex` is gone rather than left
around to be reached for again.

Three things about these worth knowing before changing them:

- **The calculator is a tokeniser and a recursive-descent parser, not `eval()`.** The query is
  arbitrary text from a text field, and `eval` in QML runs it with the calling file's scope — every
  service singleton, every property, `Qt.exit`. The parser understands numbers and operators and
  nothing else, so there is no path from the input to the engine. There are tests for exactly this
  ("the input is data, not code"); keep them if you touch it.
- **Emoji data is not in this repo.** `modules/quickshell.nix` links `emoji-test.txt` out of the
  `unicode-emoji` package to `Config.emojiDataPath`, and `EmojiService` parses it on first use.
  So the names are the official CLDR ones and the set tracks the standard. Skin-tone variants are
  dropped — five of every gesture, all sharing one name, would fill an eight-row list.
  **The link only exists after a `nixos-rebuild switch`**; until then the mode says so rather than
  looking empty (`LauncherService.emptyReason`).
- **Clipboard history comes from clipcatd**, which this system already runs as a user service
  (`modules/clipcat.nix`) — so the launcher reads the history the rest of the session shares rather
  than keeping its own. `clipcatctl list` gives one `<hex-id>: <preview>` line per clip, flattened
  and truncated by clipcat itself (verified against a 630-clip history, so line parsing is safe).
  Search is therefore over *previews*, which is approximate by construction: searching full content
  would mean a `get` per clip. Activation uses `promote`, not get-then-copy, so the content never
  round-trips through this process. The history is re-read on every entry into the mode — a
  clipboard list one paste out of date is worse than useless.
- **`Hyprland.toplevels` is not reliable for membership**, which is why `WindowsService` reads
  `hyprctl clients -j` through a `Process` instead. Measured on a live session: Hyprland reported 5
  windows while `Hyprland.toplevels.values` held **29**, all of them closed earlier in the session.
  It accumulates rather than double-counts — a fresh Quickshell process sees the correct 5, and
  repeated `refreshToplevels()` calls add no duplicates — but nothing prunes it. The model is still
  fine for *watching* (the service re-refreshes on the compositor's window events); just do not
  trust its contents as the current window list. Note also that a toplevel exposes
  `title`/`address`/`workspace` but **not** the app class, which lives only on
  `lastIpcObject.class`.

`LauncherService.prepareMode()` is the hook for a mode that needs to fetch something on entry. It
is called from `applyMode()` *and* from `reset()`, because a launcher opened straight into a mode
never passes through the former. Do not load from inside the `results` binding — that makes a fetch
a side effect of evaluating a property.

Two consequences worth knowing before touching island focus:

1. **`island.keyboardActive` is `keyHandler.activeFocus || launcherView.inputFocused`.** It has
   to be. A focused text field takes Qt focus *away* from `keyHandler`, so reading `keyHandler`
   alone the island would conclude it had lost the keyboard while the user was typing — and then
   `focusRegain` asserts `Exclusive` focus and never steps down. `Exclusive` suppresses pointer
   delivery client-wide (DI-005), so clicking a launcher row would stop working.
2. **Focus has to be handed back.** Because `keyboardActive` stays true across the whole
   transition, `onKeyboardActiveChanged` never fires on close and never re-focuses `keyHandler`.
   `onLauncherOpenChanged` does it instead. Without it the island keeps the compositor's keyboard
   focus but has no focus item inside it, and the ring stays dead.

The launcher is also modal over the views: `IslandService.cycle()`/`cycleUp()`/`peek()` all
early-return while it is open, and both the wheel handler and the empty-space click handler treat
it the way they treat the notification centre — its background is content, not empty island space.

It is a **panel-shaped** surface, so it shares the notification centre's corner machinery:
`island.panelShape` is `notificationOpen || launcherOpen || menuOpen || controlOpen`, and `panelCorner` picks
whose radius applies. A capsule radius on a 394px-tall pill is an oval.

### Icon menus are a surface, not a popup

Right-clicking an icon in the applications view morphs the pill into `MenuView`, the menu behind
that icon. It is an overlay view like the launcher — out of the scroll cycle, entered deliberately,
left through the island's back gesture — and it is panel-shaped for the same reason.

**One surface, two sources**, because to the user they are one thing: the menu behind an icon.
`IslandService.menuKind` says which, and `MenuView`'s row accessors (`isSeparator`, `rowText`,
`rowEnabled`, `rowSubmenu`, `rowIcon`, `rowGlyph`, `rowState`) are the only place the difference
lives:

| kind | rows | activating one |
|---|---|---|
| `"tray"` | the item's DBusMenu, via `QsMenuOpener.children` — submenus, checkable entries, separators, entries that come and go while it is open | `triggered()` on the entry |
| `"app"` | Open, the desktop entry's actions, then the windows the app has open (`WindowsService`) | `execute()`, the action's `execute()`, or `WindowsService.focus()` |

Why in the pill rather than in a popup window beside it: a StatusNotifierItem's menu is a DBusMenu,
i.e. a *model*, and Quickshell hands it over as one, so rendering it costs a list. A second window
would have to win keyboard and pointer focus away from the island and give them back, which is the
problem `WlrKeyboardFocus` already makes hard enough once (DI-011).

- **Left click does the thing, right click opens the menu** — one rule for both kinds of icon, so
  the right button always means "what else can this do?". A long press is the same gesture, and
  Shift+Enter is its keyboard parity. The exception is a tray item that declares it has no
  activation (`ItemIsMenu`, which Quickshell surfaces as `onlyMenu`), where the menu *is* the
  primary action.
- **State is `IslandService.menuKind` + `menuTarget` + `menuPath`**, not the view: the back stack
  lives in the service, and each submenu is one level in it. Backing out of the root menu lands on
  the icon row it was opened from — for a tray menu that means the tray, which is why `trayOpen` is
  left set underneath it.
- **Two `QsMenuOpener`s, not one.** An opener holds its menu open — which is what makes the
  application populate it — so the root one stays on the item's own menu for the life of the
  surface while the second follows the submenu being shown. Repointing a single opener would close
  the menu whose handle the submenu came from.
- **A checkable entry leaves the menu up; everything else closes the island** via `finishMenu()`,
  the same split (and the same reasoning) as `finishLauncher()`: a setting is something you may
  toggle twice and want to see confirmed, a command is the end of the interaction.
- **Entries the application greyed out are hidden from input, not disabled**, because the keyboard
  ring walks on `visible` alone and `enabled: false` is not input isolation anyway (§6 pitfall 1).
- **A tray item's name is not its `title`.** That property is optional and applications leave it
  empty (measured: Vesktop publishes the id `vesktop_status_icon_1` and no title), so `trayName()`
  falls back to the tooltip title, then a `DesktopEntries.heuristicLookup()` on the id — full id
  first, then with `status-icon`/`tray`/`indicator`/`applet` decoration stripped — and only then to
  the id itself, made presentable.
- Long menus **scroll a window of `Config.menuMaxRows`** rather than growing the pill into a
  panel, on the same reasoning as the launcher's row cap — and only the rows on screen exist, which
  is what keeps the ring walking exactly what the user can see. The keyboard reaches past the window
  because the row at its edge answers `keyboardScroll()` and scrolls it (§"Keyboard ring"); the edge
  test asks `reachableBeyond()` rather than comparing indices, because a separator and a greyed-out
  entry are rows that are not ring targets, so the last row and the last reachable row are regularly
  different rows.
- **Redundant separators are dropped** (adjacent, leading, trailing). Measured: blueman publishes
  two in a row and one at the end, i.e. two of the nine visible rows spent on dividers.
- An empty list is **normally a tray menu that has not arrived yet** (`AboutToShow` is a DBus round
  trip), so the "No actions" message waits `durationStandard` before replacing "Opening…". An
  application menu always has Open, so it is never empty.
- The `menu` IPC target drives and reads all of it (`trayItems`, `pins`, `tray <i>`, `app <i>`,
  `entries`, `activate <row>`, `scroll <delta>`, `up`, `close`) — the surface is otherwise
  reachable only by right-clicking an icon, and what an application published is invisible from
  outside.

### The control centre is three named pages of tiles, two levels deep

Clicking the connectivity indicator in the default view morphs the pill into `ControlView`: one
vertical stack at a fixed content width (`Config.controlWidth`, 320 — the same 344 total the clock
panel is). A **tab rail** and the power button in the header, then **one of three pages**, then the
brightness, volume and microphone sliders — each with **one round toggle beside it**: night light,
output mute, mic mute. It is an overlay view like the launcher and an icon's menu, and panel-shaped
for the same reason.

**The island's actions view is gone, and this is where it went.** It was the fourth cycle view: one
row of 24px circles, reached by scrolling past the workspaces, with submenus that swapped the row's
contents in place. Everything it offered is here, and a second level for the groups.

**A page is a category of control, not a screenful of overflow.**

| | |
|---|---|
| **Connect** | Wi-Fi, Bluetooth, hotspot, airplane, Tailscale |
| **System** | DND, always awake, power mode, gaming mode, Kanata, input devices |
| **Tools** | screenshot, record screen, record audio, OCR, colour picker, dictation, assistant |
| **header** | the rail · power |
| **always on screen** | brightness + night light, volume + mute, microphone + mute |

**Two shapes, and the page tells you which kind of thing you are looking at.** A *setting* and an
*action* are both a capsule tile (`ControlToggle`): the tile says what a control is called **and what
it is doing** — which SSID, which power profile, which area a recording will take, whether one is
running — which is what a bare circle cannot. A *level* is a full-width slider with its own second
control beside it. And **anything with a level behind it wears a chevron, which is a target**: the
body acts, the chevron opens the group.

It took three attempts to land there and each was right about something, which is why all three are
written down:

1. **One paged grid of nineteen tiles.** The tile was right; the mixing was not — the five things
   reached for most often (a screenshot, the two recordings, the picker, dictation) sat on pages two
   and three, a scroll away from a panel that had just opened, and a row of 5px dots could only say
   "second of three" about pages that differed by nothing but what had fitted.
2. **Six 28px circles in the header.** Always in the same place and never paged away, which fixed
   the hunting — and a circle can say a glyph is lit and nothing else. Six indistinct discs whose
   only readout was a tooltip you had to hover, three with a second level behind a right click
   nothing advertised, one a start/stop and one a way to another surface: four kinds of control
   wearing one shape.
3. **A Tools page of full-width rows.** Each row said its name, its setting and whether it was
   running — all true, and it bought a 190px status line. It cost one page in the panel with a
   layout of its own, a second row component beside the group rows that already existed, and a shape
   that said "not a tile" about controls that behave exactly like tiles.

So: a category per page, in the panel's one control shape. **The cost is the long readout**, and it
is a real trade rather than a free win — a tile is 156px wide, which leaves 99px for each of its two
text lines and 81px once a chevron's column is reserved, where a row had 190. "Region, window or
screen" is not there. The status says what the next press will *do* ("Region", "Region · 3s",
"Recording") and the full picture is in the tooltip and behind the chevron.

**Measure with `FontMetrics.advanceWidth` before writing a label into this grid**, and measure the
*tile*, not the arithmetic: the figure written down here for months was 87px, from
`(controlWidth - 2·padding - tileGap)/2` less the circle and two insets — wrong by 12px, because the
panel's padding belongs to the **slot** that holds this view and not to the view, so the grid gets
the full `controlWidth`. `islandDebug ring` reports `ControlToggle w=156`, and `islandDebug scene`
reports the text column at 81 on a tile with a chevron. The wrong number was conservative, so
nothing elided until the chevron needed paying for (below).

- **The rail names the page you are on, and the other two are bare glyphs.** Three icons with three
  labels is ~210px of a 276px header, so only the selected segment carries its word and the capsule
  eases between widths — one object sliding along a rail, rather than three buttons swapping styles.
  A dot could not do this: a category has to be nameable, and a name is something you can aim at.
  (The clock panel reached the same conclusion later and for a sharper reason — see below: its dots
  were clickable too, but what paged them was Up/Down, and that left the arrow keys with nothing to
  walk a page's own controls with. It has a rail now, with no words on any segment, because eight
  of them do not fit across 320px with words.)
- **Power stayed in the header.** It is the one control here that can end the session and it is
  reached for from every page, so it is pinned to the corner it has always been in, tinted in the
  danger accent, and opens the catalogue's own Power group as the second level.
- **The panel is as tall as the page it is showing**, and that is a deliberate reversal of what was
  this panel's one hard rule. A grid is exactly its own rows (`ControlTileGrid` counts its children),
  so the sliders sit under the last tile rather than under a row of nothing: 354px on Connect and
  System, 410px on Tools. The sliders therefore *move* when you change tabs — which is precisely
  what the fixed height existed to prevent, and is the trade that was asked for. The clock panel
  still works the old way.
  - What keeps it off DI-004: the height the pill eases to (`ControlView.pageHeight`) is a **step
    function of which page is showing**, arithmetic on a tile count and never a readback of
    anything animated. The pill's own `Behavior on height` is what animates.
  - The pager's box animates where that steps, because the box is the *clip* — a clip that stepped
    would crop the outgoing page's bottom row the instant the page number changed. It also holds
    the **taller of the two** heights while the slide runs, since height and `x` otherwise reach
    their targets at the same rate and the tall page is cropped as it leaves.
  - `Config.controlPageHeight` survives as the worst case only: the window reserves the deepest
    grid once, because resizing the Wayland buffer per page change would resync with the compositor
    mid-morph (DI-003).
- **What a tile's status line printed is in the tooltip**, which can say more than the tile ever
  could: a tooltip is a bubble sized to its content, not 68px of elided text beside a chevron, so
  "Mode · Timer · Microphone · Right click: Options" is four rows of `TooltipRows` where the tile had
  room for one of them. A row whose value is empty is dropped, which is how "wf-recorder: Not
  installed" appears and nothing else does.
- **The left click acts; a right click opens the options.** That is already this panel's gesture for
  "the settings belonging to this control" — it is how a slider opens its device list — so there is
  one gesture rather than two, and **Shift+Enter** is the keyboard's half of it (`secondaryAction`).
  Screenshot is the exception and opens its group on the *left* click: there are three shots and no
  mode to default to. A chevron is what the tile wore instead, and a 28px circle has nowhere to put
  one.
- **A running recording is a red circle with a square in it**, which outranks the lit "my group is
  open" tint: what the machine is *doing* matters more than which group the panel is showing.
- **Power is pinned to the corner, separated by a wider gap** (`controlHeaderPowerGap` against
  `controlHeaderButtonGap`) and tinted in the danger accent where the actions are monochrome. It is
  the one button in the strip that can end the session, and at the run's own spacing it read as a
  seventh capture action.
- **The run is one `HeaderAction` inline component**, six call sites deep, so a call site names the
  glyph, the action and the tooltip and nothing else. It is deliberately not in `modules/common`: a
  header action is this panel's shape and the colours are the panel's own ground (0.15 resting, 0.25
  hovered, 0.4 lit). It moves out on the second surface that wants one.
- **No group has an owning tile any more.** `revealGroupOwner` / `slotForGroup` and the tiles'
  `property string group` are deleted: they existed so a group opened from outside the panel could
  page the grid to the tile it belonged to, and a header button does not page.
- **Seven buttons is what fixes the size.** 7 × 28 = 196px of button, 30px of gap inside the run and
  8px before power comes to 234px against the 276px the panel has inside its padding, leaving the
  page dots their 15px. Measured: seven 32px buttons do not fit across this panel, and a 24px circle
  holds no legible glyph. Verified with `islandDebug ring` — six `HeaderAction` at a 34px stride from
  x 78, power at 284, right edge flush with the content's.
- **The assistant is a surface, not an action** — `IslandService.agentOpen`, following the clock
  panel's shape exactly, with no catalogue node behind it and nothing for a group to hold. The button
  is live and goes somewhere, and `AgentView` says for itself that nothing is answering yet: dimming
  the way in would have said "not now" where the truth is "not built". It carries no service because
  there is no session to own, and it is a compact row rather than a panel because there is nothing to
  lay out — a conversation changes all three together. `island openAgent|closeAgent|toggleAgent`
  drives it.

**A group of actions opens as its own view** (`ControlGroupView`), not as a strip inside the panel.
The Power group from the header button, the screenshot modes and the recording options from their
tiles' chevrons: the grid and sliders slide out to the left, the group arrives from the right at its
own height, and the pill morphs around it. A strip of circles under the grid was built first and was
the wrong answer twice over — it reproduced the row the merge set out to delete, and four to six
actions with names, hints and settings are a *list*, which wants the surface. Rows carry the glyph in
a circle, the action's name, the line the catalogue writes under it, and on the right whatever the
action is *set to*: a tick for an active toggle, the value for a cycle, a chevron for a nested group.
- **Destructive rows confirm by being held**, as they did as circles — but the progress sweeps across
  the row in the danger accent instead of filling a ring around a 24px button, because that is the
  shape a 40px row has. Same 900ms, same drain on early release, and the same
  `beginHold`/`endHold`/`held` contract `HoldToConfirmButton` uses, which is what makes Enter held on
  one of those rows confirm exactly as the pointer does.
- **Leaving a group is the island's own back**, not a button in the view: Escape, Backspace, or a
  right click on the dim backdrop. No surface in this island carries a back button (§"Clicks, scroll,
  gestures"), and a group is not an exception to that.
- **The two levels cross-fade and slide `Config.controlLevelSlide` (24px)**, which is a hint about
  direction rather than a journey: the view conveyor moves a whole panel width because those views
  are *beside* each other, and these two are one *inside* the other.
- **Both levels stay in the scene.** Every second-level surface sits at zero opacity with nothing
  open, rather than being loaded and unloaded around the panel: the pill's height eases *to* the
  incoming level, and a surface that does not exist yet has no height to ease to (R-C2).

**The Wi-Fi and Bluetooth tiles' chevrons open pickers, which are the same slot as a group.**
`ControlWifiView` lists what is in range; `ControlBluetoothView` lists what is paired and what
discovery turns up. They arrive the same way a group does, with the same slide and the same height
contract, and they are held in the *same* piece of state — `ControlService.group`, as the reserved
ids `@wifi` and `@bluetooth`.

One slot and not a second property, because "only one second level is ever open" has to be true by
construction rather than by two flags agreeing — the same argument that makes `ControlService.menu`
one string instead of three booleans. The `@` is what says "not a catalogue id": `ActionsService.node`
returns null for these, which is what `ControlView.groupShown` switches on, and the catalogue *does*
have nodes called `wifi` and `bluetooth` (the radio toggles), so without the sigil they would
collide.

- **A picker has a header; a group does not.** A group opens already explained by the tile that was
  pressed, so a header would repeat it. A picker has to say that a search is *running* and how many
  results it has — "Scanning…" becoming "12 in range" is the only feedback a radio search can give,
  and without it an empty list and a search in progress look identical.
- **Scanning runs only while the picker is open.** `NetworkService.scanning` drives
  `WifiDevice.scannerEnabled` on every Wi-Fi device; `BluetoothService.setDiscovering` drives the
  adapter's own `discovering`. Both cost the radio airtime continuously, and nothing should pay for
  that while the surface reading it is closed. Verified from outside: with the panel open on Connect
  but no picker, `network state` reports `scanning: false` and one network in range (the one we are
  on); with the picker open, 15.
- **It is all native.** `WifiNetwork` carries `signalStrength`, `security`, `known` and
  `connect` / `connectWithPsk` / `disconnect` / `forget`; `BluetoothDevice` carries `connect`,
  `pair`, `forget`, `trusted` and `battery`. No part of either picker shells out to `nmcli` or
  `bluetoothctl`. Measured against this machine's own radio, because the units are not obvious:
  `signalStrength` is **0..1** (not 0..100), `security` is the `WifiSecurityType` enum, and
  `nmSettings` is non-empty exactly when `known` is true.
- **A row's body does the one obvious thing, and a right click forgets.** Wi-Fi: join it, or leave
  it if we are on it, or open the passphrase field if it is secured and unknown. Bluetooth:
  disconnect if connected, connect if known, pair if not. Forgetting is the trailing button *and*
  `rightClicked`/Shift+Enter, and it has to be both — the ring stops at whichever item carries
  `clicked` and does not walk its children, so a button nested in a row the ring has claimed is
  unreachable by keyboard otherwise.
- **A known network is never asked for its password.** `needsPsk` is false when `known` is true,
  because NetworkManager already holds that secret; prompting for a password the system has is the
  thing a picker must not do. An *enterprise* network that is unknown is the one row this shell
  cannot act on — `connectWithPsk` cannot express an identity, a method and a certificate — so it
  stays in the list, dimmed, saying "Enterprise · needs nmcli".
- **The passphrase field is one item, never reparented into a row.** A scan republishes the network
  list every few seconds, and destroying a delegate destroys its children: a field living inside a
  row would lose the half-typed password and the keyboard focus with it. So the rows are placed by
  arithmetic in a plain `Item` (`rowY`, which shifts the rows *below* the asking one down) and the
  field is their sibling. Which SSID is being asked is `ControlService.authSsid` — in the service for
  the same reason, since the row holding it is destroyed and rebuilt under the user's fingers.
- **It is the one field in the island that takes focus on arrival**, and the clock panel's task
  field is the one that must not: that one is reached by *scrolling*, so a grab would swallow the
  Up/Down that got you there, while this one is opened by clicking the network you want, so typing is
  the next thing that happens. `ControlView.inputFocused` reaches `IslandModule.keyboardActive`,
  which it must — reading only its own key handler, the island would conclude it had lost the
  keyboard mid-password and start asserting Exclusive focus, which costs the pointer client-wide.
  Escape clears the field *and* withdraws the question; Escape again leaves the picker.
- **Pairing is the "just works" kind and the status line says when it is not.** A device that wants a
  passkey typed in or a comparison confirmed needs a BlueZ *pairing agent*, which Quickshell's
  binding does not publish. Headsets, speakers, mice and phones pair from here; a keyboard asking
  for a code will fail, and `bluetoothctl` is the way through that.
- **Connecting a paired device also trusts it.** BlueZ will not let an untrusted device *initiate* a
  connection, so a headset paired without the flag works for one session and then appears dead the
  next day. Done on connect rather than on sight: flipping a security flag on every device BlueZ
  remembers would be the shell deciding something it was not asked to, and connecting one is the
  user asking. This machine's own WH-1000XM4 reads "Paired, not trusted" in the picker, which is
  where that was noticed.
- **Five rows, then it scrolls.** `Config.controlPickerMaxRows`, with the same windowed slice and
  `keyboardScroll` contract `ControlDeviceList` has — only the rows on screen exist as items, so
  walking the ring off either end moves the window by one instead of handing the move on. The cap is
  what keeps the surface inside the height the window reserved (DI-003): how many access points are
  in the air is not this shell's decision. Measured: 5 rows is a 260px panel, 300 with the
  passphrase field open, and a 2-device Bluetooth list is 134.

- **Paging is horizontal, and that is forced by the indicator.** The position readout is a row of
  dots, so the motion has to be along the axis the dots are: a grid that slid upwards under a row of
  dots left the dots describing an axis nothing moved on. One wheel notch is one whole page, which
  is what gives the dots something to count — a notch per row read as a scroll with nowhere to stop.
  A touchpad has no notches, so a page there is `Config.scrollPageStepPixels` of travel through
  `WheelStepper`, and a horizontal two-finger swipe pages too (`horizontal: true`) because that is
  the gesture the motion looks like.
- **The page is the state, not a row offset** (`ControlService.togglePage`). With a tile count that
  is not a multiple of the page size the last page is clamped short, so two different pages would
  round to the same row offset and the dots would stop matching. Keeping the page and deriving the
  position means the indicator and the scroll agree by construction. It lives in the service because
  a view can be unloaded and a session must not be (DI-016) — paging to Tailscale and then opening a
  device list must not snap back to page one.
- **Tiles are placed by arithmetic from a slot number**, not wrapped in per-row or per-page
  containers: a slot's page, column and row are `slot / 6`, `slot % 2` and so on. Adding a toggle is
  appending one tile with the next number and bumping `toggleCount`.
- **Off-page tiles stay in the scene, and the keyboard ring walks all fourteen of them.** They used
  to be `visible: false` a page at a time — one flag taking them out of the pointer's reach and the
  ring's together, on DI-008's reasoning — and the cost was that the ring could only ever reach the
  six tiles on screen: seven settings had no keyboard route at all, and the only way to the
  Tailscale tile was to scroll the grid with a pointer. The pointer cannot reach them anyway for a
  reason that is geometry rather than a flag: a page is a whole `pageStride` (the panel's width plus
  the gap) from the next, so an off-page tile sits entirely outside the panel and so outside the
  window's input mask, which is the pill and the hover strip — the compositor never delivers a point
  over one to this window. The grid's `clip` is the second line of defence and keeps them out of the
  frame. So the ring walks the lot and **the page follows the ring** (`keyboardReveal`), paging is a
  view of the grid rather than a gate on it, and `ringContents` no longer mentions the page at all:
  paging stops rebuilding the ring mid-gesture. `keyboardRetarget` closes the loop the other way for
  a page turned by wheel or IPC under a selected tile, and `pageOffset` is what bumps `layoutTick`
  so the ring stays mapped to its tile for the length of the slide.
- **A tile with no hardware behind it swallows its activation; it is not skipped by the ring.**
  `ControlToggle` splits the two: `clicked` is the input event — the `MouseArea` reports one, and
  the ring makes one by calling it on the tile root — and `activated` is the action, which
  `onClicked` only emits while `interactive`. One place for the rule, so the pointer and the
  keyboard cannot disagree. Skipping those tiles instead was tried first and was wrong: with the two
  input placeholders out of the walk, the grid's **last page held nothing reachable**, so the
  keyboard could page once and no further. A tile is also the one control here that can say *why* it
  cannot be used ("No backend yet", "Not logged in"), which is worth being able to read with the
  keyboard. Tiles use `onActivated:`, not `onClicked:`.
- **The keyboard also asks `interactive` itself, before it calls anything** —
  `IslandModule.isInertItem`, checked by `primaryAction`, `secondaryAction`, `middleAction`,
  `longAction` and `beginSelectionPress`. It has to, and this is the part to understand before
  touching either side: `interactive` gates a control's own `MouseArea` on `visible` (DI-008), which
  stops the *pointer* and nothing else. The ring reaches a target by calling `clicked()` on it
  directly, and a signal emitted from outside never passes through the gate — so a dead control
  answered Enter while refusing the mouse. That was harmless while no `IconButton` in a ring was ever
  non-interactive, and stopped being harmless when the header became six action buttons, four of
  which are dim on this machine for want of grim, slurp, wf-recorder and hyprpicker. One place for
  the rule, which also closes the gap the two mute `ToggleButton`s beside the sliders used to carry.
  `ControlToggle` keeps its own split and is simply guarded twice; a raw `MouseArea` has no
  `interactive` property, so the test reads `undefined` and leaves it alone.
- **The power actions are a group like any other.** The header button calls
  `ControlService.toggleGroup("power")` and the catalogue's own six nodes open as the second level,
  with the same `ready` on the lock that needs hyprlock and the same press-and-hold on the four that
  throw away unsaved work. There is no `powerOpen` flag any more: one piece of state
  (`ControlService.group`) says which group the panel has open, which is what makes "only one at a
  time" true by construction.
- **Opening a group closes a device list and vice versa.** They are different kinds of thing — a list
  expands *inside* the panel, a group *replaces* it — but a list under a grid that is sliding out has
  nowhere to be, and the panel's height is a step function of both.
- **A header button is smaller than a tile's circle** (`controlHeaderButtonSize` 28 against
  `controlTileIconSize` 34). Nothing in the header is a setting — at the tile size the buttons read
  as a row of toggles that had escaped the grid.
- **Which button does what, and what it opens.** A control either acts or opens its group, never
  both ambiguously: Screenshot opens its group on the left click (there are three shots and no mode
  to default to), Record screen and Record audio *start and stop* on the left click and open their
  options on the right (that is the thing you reach for, and the mode is a setting behind it), Colour
  picker, OCR and Dictation simply run, the assistant goes to its own surface, and power opens the
  catalogue's Power group.
- **The catalogue nodes stayed.** Everything the panel took over carries `IslandAction.onRow: false`:
  the node keeps its id, stays in the launcher's actions mode and stays runnable by
  `actions run <id>`, but nothing in the panel draws a second copy of a control it already has. That
  is a third kind of absence, distinct from `shown` (gone from everything) and `ready` (there but
  dim). `ActionsService.groupNodes` applies it; `flatten` deliberately ignores it, so the launcher's
  list stays complete. `listed` is the fourth kind: an *option* of an action (the three screenshot
  areas, a recording's timer) is not an action, so the launcher's flat list skips it while
  `actions run <id>` still works — 30 rows listed, 40 nodes runnable by name.
- **A status line is sized against the tile, measured not guessed.** A tile has 99px for text, or 81
  once a chevron's column is reserved. "Region, window or screen" came to 141px at 11px and would
  have elided to "Region, wi…", which says less than nothing.
- **`ControlToggle`'s chevron is centred in the tile, and the text column reserves its width.** It
  used to sit level with the *status* line with only that line narrowed, on the grounds that a label
  must not elide — which left the mark two thirds of the way down a 48px capsule whose circle is
  centred at the other end, i.e. visibly bottom-aligned. Centring it costs both lines 18px
  (`controlTileChevronSize` + `controlTileChevronGap`), and the labels were re-measured against the
  81 that leaves: exactly one did not fit — "Record screen" at 85.1, which is **"Record"** now, its
  glyph and tooltip carrying the rest — and "Input devices" cleared it by half a pixel, which is not
  a margin, so that tile is **"Inputs"**. Everything else clears by 2.6px ("Record audio", 78.4) or
  more, and tiles with no chevron are untouched: the reserve is conditional on `hasMore`, so "Do not
  disturb" at 85.8 keeps the full 99. Seven tiles declare a chevron today — the screenshot, both
  recordings, the assistant, the power profile, the input devices, and now Wi-Fi and Bluetooth.
- **Night light is the button beside the brightness slider**, where output mute sits beside volume,
  because it is the same kind of thing: a second control over what that slider governs. It went to a
  tile on a settings page for one revision and came back, which is the right answer — a tile two taps
  away on another page is a setting, and this is part of the control. Amber rather than white,
  because that is the colour of the effect. **A right click expands a warmth slider under the
  brightness row** — `ControlService.menu` gains `"warmth"` as a third value rather than growing a
  flag, so "only one expansion is ever open" stays true by construction.
- **`IslandService.openActions(id)` is all that is left of the actions view's navigation.** It opens
  the control centre (which claims the spawn surface, commits the island and takes the pill off
  whatever else held it) and expands the group named by `id`. The view had a *path* through the
  catalogue, one level per submenu entered, with its own enter/leave/reset and a place in the back
  stack; a panel with one group open needs none of that. `ActionsService.ancestors`/`pathTo` went with
  it, and so did the `parentSub` history they replaced.
- **A running recording takes the island's home position, not the island.** `recordingView` used to
  park the *whole* island on the recording's submenu, from whichever view you were on, for the
  length of the capture. What stands there now is `RecordingView` in cell 0 of the cycle, and the
  difference is the scroll: the other two views are where they always were. See
  §"A capture takes the island's home position" for the whole of it.

**Each control carries its own surface, and nothing groups them.** A dim capsule behind a tile, the
track behind a slider — but no card around the grid and none around the sliders. A box around
controls that already have shapes of their own would be a second outline inside the island's, and
the stack's spacing already says which controls belong together.

- **A tile's surface is dimmer than the circle it holds** (0.07 against the circle's 0.15 when
  off). Both are translucent white over the panel, so the circle composites on top and lands near
  0.21 — it reads as sitting *on* the tile instead of dissolving into it. Hover and press are steps
  up from that same ground, so resting state and feedback are one scale rather than a tint
  appearing out of nothing.
- **A tile is a capsule with its circle nested concentrically into the rounded end.**
  `Config.controlTileInset` is *derived* from the tile height and the circle size, so that inset
  plus half the circle is exactly half the height — the capsule's own radius. Circle and corner
  therefore share a centre. Deriving it is the point: changing the height or the circle alone would
  break the concentricity silently.
- **A slider's knob has no fill.** The icon rides the leading edge of the track fill and the fill
  is the only thing marking the position. A distinct white disc read as a separate *object* on an
  otherwise surface-only panel, and it said what the fill already said. Tinting it to match the
  fill instead of removing it does not work: both are translucent, so the overlap doubles the alpha
  and the disc returns as a brighter circle. The knob metrics stay because the value mapping still
  measures against them.
- **A control that cannot be driven takes no input.** `ControlSlider.interactive`,
  `ControlToggle.interactive` and `ToggleButton.interactive` all gate their `MouseArea` on
  `visible`, never `enabled` — a disabled `MouseArea` is not reliably out of the input path
  (DI-008), and `visible` is also what the ring walks, so one property removes the control from the
  pointer's reach and the keyboard's together. Verified with `island-probe scene`: a collapsed
  device list and every row inside it report `visible: false`.
- **`dimmed` and `interactive` are different facts.** A muted sink is dimmed but fully adjustable,
  because a muted device's level is still a real setting. Only a device that cannot report or
  accept a level is non-interactive.

- **State splits the usual way.** `IslandService.controlOpen` is which surface the island is
  showing; `ControlService.menu` (`"output"` / `"input"` / `""`) is which slider has its device
  list expanded. One string, not two booleans, so "only one list open at a time" is true by
  construction rather than by maintenance.
- **A slider owns no value.** Each binds to its service and every gesture calls out, so the system
  stays the single source of truth — a keybind or another application moving a level moves the
  slider, because there is no local copy to drift. The one exception is documented in
  `BacklightService`: a request shows immediately and a timer holds the sysfs poll off until
  `brightnessctl` has applied it, because the poll is on a 200ms tick and the knob would otherwise
  trail the cursor by one. The hold expires unconditionally, so the device always wins again.
- **Brightness writes are throttled; volume and mute are not.** Volume is a property write on a
  bound pipewire node, while every brightness write is a *subprocess* — unthrottled, a drag is ~60
  process spawns a second. Leading edge plus a trailing write, so the first request goes out at once
  and the value the drag ended on is the one that lands.
- **The value mapping is over the usable track** (`width - 2*inset - knobSize`), not the width, so
  0% and 100% land exactly at the ends. The fill is never narrower than the knob, which is what
  keeps the icon inside the knob sitting on the filled part at every level.
- **The device list expands inline and the island's height follows.** This is the part to
  understand before changing it: `ControlView.implicitHeight` is computed from *state* and is
  deliberately **not** read back off its own `Column`. It is the pill's layout input, so deriving
  it from the list's animated height would be DI-004 (a layout input that is a function of an
  animated value) and the pill's `Behavior on height` would be chasing a moving target. The list's
  own height animates on the same duration and easing, started by the same state change, so the two
  run in lockstep — which is what makes the content below push down at exactly the rate the panel
  grows. `Config.controlMenuMaxRows` caps the list (longer ones scroll) and is what bounds
  `Config.controlMaxHeight`, the term the window reserves.
- **The outside click is a geometric test, not a grab race.** The panel's background `TapHandler`
  takes a passive grab and so fires *alongside* whatever is above it — which is what lets a click
  on one slider dismiss the other's list. The cost is that it also fires on a tap on a device row,
  which would close the list on the same frame and throw away the pick delay, so a tap inside the
  open list is explicitly not an outside click. Written as a bounds test rather than relying on
  which of a handler and an overlapping `MouseArea` wins, because that is exactly what DI-006 and
  DI-008 were.
- **Picking a device waits `ControlService.pickDelay` (180ms) before closing**, so the tick is
  visibly on the row that was clicked. The timer lives in the service, not the view: a view can be
  unloaded and a pending close must not be, and `reset()` stops it so a pick made just before the
  panel closed cannot fire into the next time it opens.
- **Arrow keys move an *engaged* slider instead of the ring.** A ring target exposing
  `keyboardAdjust(direction)` is a continuous control, and `IslandModule.adjustSelection()` offers
  it the key before navigation gets it — but only after Enter has stepped into it, and Enter or
  Escape steps back out (§"Keyboard ring"). Taking the arrows on selection instead stranded the ring
  on the first slider, which is what made Tab the only way to the mic slider or back to the grid.
  **Tab / Shift+Tab** still move the ring whatever is selected, including out of an engaged slider —
  free to use, because the only other surface that wants Tab is the launcher, whose text field never
  reaches `handleKey`.
- **A device list is reachable past its sixth row from the keyboard.** The row at the window's edge
  answers `keyboardScroll()` and scrolls `ControlDeviceList.offset` by one, and `scrollBy()` returns
  whether it moved so the ring can tell "scrolled" from "already at the end" — at the end it hands
  the move on to the next slider, which is where the ring should go.
- **Escape dismisses an open device list rather than closing the island.** This is the one
  exception to "Escape closes, immediately and from any depth", and it is narrow on purpose: a list
  is a *menu*, Escape dismissing the menu you just opened is what the key means wherever menus
  exist, and the list is content inside a surface rather than a surface, so "any depth" never
  described it. Backspace reaches the same place through `back()`, so the two keys agree.
- **Presence and liveness are different questions.** `hasOutput`/`hasInput` ask "is there anything
  to pick"; `sinkLive`/`sourceLive` ask "can this one be driven". Measured on this machine: the
  default source is EasyEffects' virtual node, which publishes no audio interface, so `sourceReady`
  is false while two real microphones sit in the device list. Hiding the control on `sourceReady`
  would have removed the only way to fix that, since the input list is reached by right-clicking
  the mic slider. A control whose device cannot report a level dims but stays, and still opens its
  list.
- **Airplane mode is `RadioService`'s, and the radios are not.** Wi-Fi belongs to `NetworkService`
  and the adapter to `BluetoothService`; what `RadioService` owns is the rule about both of them
  plus the memory of what they were. Which is why a control routes a radio toggle *through* it:
  "turning a radio on cancels airplane mode" is a property of the gesture, and observing the radios
  instead cannot work — switching airplane mode off turns a radio on, which would cancel the mode
  that just ended and discard the restore mid-flight. `RadioService.active` is deliberately not
  derived from both radios being off, which is what `NetworkService.airplaneMode` already reports
  for the alerts: a derived flag has no memory, and restoring needs one.
- **The hotspot is the one control with no native path at all.** Quickshell's networking API
  reports a Wi-Fi device's mode but cannot set it — no writable property, no method on
  `WifiDevice` for sharing a connection — so `NetworkService.setHotspotEnabled()` is nmcli, the
  same tool the metered poll already shells out to. Starting it is
  `nmcli device wifi hotspot ifname <dev>`. Stopping it brings the *connection* down rather than
  disconnecting the device: `nmcli device disconnect` marks the device manually-disconnected and
  blocks autoconnect, so turning the hotspot off would leave the machine off Wi-Fi until something
  reconnected it by hand. The connection to bring down is looked up as whichever one is active on
  the AP-mode device, not assumed to be called "Hotspot" — that is only nmcli's default name.
- **The night light holds a daemon up and changes its temperature; it is not the process's
  lifetime.** That is what makes it a real control rather than a switch. It used to be
  `hyprsunset -t 4000` started on and killed off — which makes changing the warmth while it is on
  impossible (the kelvin was a `readonly` constant, because nothing could have applied a new one)
  and makes "what is the screen wearing" unanswerable (the only state was "is the process up").
  Measured on hyprsunset 0.4.0: the daemon opens an IPC socket and `hyprctl hyprsunset …` drives it —
  `temperature <K>` sets, `temperature` reads back, `identity` returns the screen to no shift. So it
  is held up for the session at `--identity` and both the toggle and the slider are one request
  against it. Verified every step 2500→6500K comes back as the value asked for; off reads back as
  6500, which *is* no shift, so the slider's cold end and the toggle being off agree by construction.
  The slider carries a 0..1 *level* rather than kelvin, inverted — more night light is a lower
  temperature, and a slider that emptied as the effect grew would be backwards.
- **The radios are native writes, with one fallback that had to be measured.**
  `Networking.wifiEnabled` and `BluetoothAdapter.enabled` are both writable, so neither needs
  `nmcli` or `bluetoothctl`. But BlueZ cannot power an adapter that rfkill is holding down —
  measured: `rfkill` reported `Soft blocked: yes`, BlueZ `PowerState: off-blocked`, and the property
  write was accepted and did nothing. That block is how "turn Bluetooth off" is usually
  implemented, so an adapter switched off by anything else is likely to be found exactly that way.
  So `BluetoothService` runs `rfkill unblock` *and waits for it to exit* before the property write
  (it is a subprocess, so "before" is not the next line), and reverses the order on the way down.
  Wi-Fi needs none of this: NetworkManager owns rfkill itself.
- IPC: `island openControl|closeControl|toggleControl` drives the surface; `network
  hotspot|toggleHotspot|state` drives and reports the hotspot (and which interface it resolved);
  `control menu|toggleMenu|closeMenu|group|toggleGroup|closeGroup|page|view|next|previous|state`
  drives the inline expansions (`menu output`, `menu input`, `menu warmth`), the group the panel has
  open as its second level (`group power`, `group capture.video`) and which page is showing
  (`page 2`, `view tools`); `control hardware` reports which controls are
  being offered and why, since each flag comes from a different subsystem (sysfs, pipewire,
  NetworkManager, BlueZ) and any one of them can be the one that is not ready. `radio
  airplane|wifi|bluetooth|state` exercises the radio rules, and `state` is the fastest answer to
  whether a restore put back what it should have.

### The clock panel is eight views with one height, and the services behind it keep running

Clicking the clock in the default view morphs the pill into `ClockView`: a calendar, the weather, a
pomodoro, a timer, world clocks, alarms, a task list and sticky notes, **one at a time**, under a
bar carrying the tab rail and the current page's actions. An overlay like the launcher, an icon's
menu and the control centre — out of the scroll cycle, entered deliberately, left through the
island's back gesture.

**The notch wears the frame's colour, and the island wears its own.** The notch is this same pill
closed, sitting flush against the top edge on top of the border `FrameModule` draws — so painting
it in the island's background made it a visibly different object stuck to the frame, a tab rather
than part of the edge. `pill.surfaceColor` is `Config.frameColor` while `notchVisible` and
`Config.backgroundColor` otherwise, animated on the open morph's own duration so the colour changes
*as* the shape does: the thing you clicked grows out of the frame and becomes the island on the way
down. (The border is already handled the same way — off on the notch, tracing the pill once open.)

**The bar replaced a column of dots, and what forced it was not the dots.** It was Up/Down. Paging
on the arrow keys left nothing to walk a page's controls with, so the keyboard could reach the
alarms page and then not select a single alarm on it — and the same was true of the calendar's days,
the timer's presets and the task list's rows. The rail is a readout you can aim at, which is what
freed the keys; the wheel still pages. Two things came with it that were not the point: each page
got its control row's worth of space back (the pomodoro and the timer are visibly roomier), and the
primary action of every page now sits in the same place, which eight pages need and five could get
away with not having.

**Eight glyphs with no words on them**, which is where this rail parts from the control centre's.
Three segments can each carry a glyph and the selected one its name; eight cannot — 8 x 28 + 7 x 4
is 252px of a 320px bar before the actions get any. So the segments are 24px circles with tooltips,
and the lit one is what says where you are. The two halves of the bar run at the same rhythm
(`clockBarActionGap` *is* `clockTabGap`): a cluster spaced differently from the rail beside it
reads as a second bar that happens to be on the same line.

**And the pages do not caption themselves either**, which is the same decision read from the other
end. The alarms page headed itself "Next: 07:30 in 21h 52m", the tasks page "2 left of 5" and the
notes page "3 notes" — each a sentence repeating what was directly underneath it, for a row of a
228px page. The first alarm in the list *is* the next one; the grid *is* the count. What replaced
the tasks line is a 4px progress bar with the sentence in its tooltip, which is a glance instead of
a read and gives the list 20px back. The two pages that kept a first line kept it because it says
something the content cannot: the calendar's month, and the weather's place and the age of its
reading.

**Four of the eight pages are two pages.** The alarms form, the notes editor, the world page's zone
picker and — new, and the odd one — the tasks page's input, which used to be a permanent row and is
now behind the plus for the same reason the actions moved into the bar: a control that is always
there is a row of the page spent on a thing you are usually not doing. All four modes are
`ClockPanelService`'s, because the island hides the view; all four close when their page goes off
screen; and `IslandService.back()` peels them before the panel.

**Every view is exactly `Config.clockPageHeight` tall, and that is the panel's one hard rule.** The
pill morphs once on the way in and once on the way out and never in between, so a view that wants
more room than it has scrolls or elides inside itself. The calendar is what decides that height
(six rows, always — see below), and every other page is laid out to fit it.

- **The pager is a strip of pages placed by arithmetic**, slid vertically, clipped to the panel —
  the same mechanism the island's own view cycle uses one level up. *Not* a `Column`: a positioner
  skips children that are not visible, so hiding the off-screen pages stacked the visible one at
  y 0 and everything past page one drew nothing (`islandDebug ring` reported the timer page's
  controls at y −444). A fixed layout has nothing to negotiate and cannot decline to run.
- **The wheel scrolls, and nothing else.** It used to page, and removing that is the second half of
  what the rail is for. Paging on a gesture made every list in here a trap: a list that *fit* its
  page handed the gesture back, so the panel turned under the cursor instead of doing nothing —
  and the catcher was scoped to the pager, so a wheel over the bar or the panel's own padding (a
  quarter of the surface) paged it with no list involved at all. There are eight tabs you can aim
  at a pixel above that.
- The catcher fills the whole view and **consumes every wheel event**, whether or not there was
  anything to scroll: the island's own handler sits below the pill and reads anything it is left as
  a view cycle (DI-036). Cycling happens to be inert while a surface owns the pill
  (`IslandService.cycle` returns on `morphOpen`), but "nothing, by luck, one level down" is not a
  contract.
- **A page publishes `listFlick` and `ClockView.scrollList` does the arithmetic**, which is the way
  round that was wrong before: four pages each carried an identical twenty-line `takeWheel`
  differing only in which mode disabled it. It sets `contentY` rather than calling `flick()` —
  `flick()` imparts a *velocity*, and a touchpad's few pixels per event came to ~180px/s against a
  4000px/s² deceleration, which is four pixels of travel and reads as a list that is stuck. A wheel
  notch (120 of angle, no pixelDelta) is halved to 60px, about two rows.
- **All four arrows are directions on the surface**, exactly as they are in the control centre
  (`keyboardSpatial`), and the tab rail is the top row of it — so Up from the calendar grid lands on
  the tabs and Left/Right walks them. Tab still walks everything in order, the per-view focus memory
  (`keyboardContext` keys the page) returns the ring to the control it was on, and Escape closes.
- **`ClockView.ringContents` carries more than the page.** The two-mode pages (the alarms form, the
  notes editor), the two conditional bar buttons (clear-done, back-to-this-month) and *the three
  lists' lengths* are all in it, because each changes what is reachable without changing the page.
  The last one was measured rather than reasoned about: a note written through the IPC appeared in
  the grid and was not in the ring until the page was changed and changed back.
- **`ClockBarActions` holds one cluster per page, all in the scene and one `visible`** — which is
  what the ring walks (DI-008), so swapping clusters costs nothing. The clusters live there rather
  than in the pages because they are the bar's layout; the three gestures that need a page's own
  state (seeding an alarm draft, taking the keyboard for a new task or note) call into the page
  through declared `Item` properties, which fail at compile time where a string lookup would fail
  silently at 2am.
- **`ClockPanelService` holds the page, the calendar's month, the alarms form's mode and which note
  is open**, because the panel is a view and a view can be unloaded (DI-016). A fresh open lands on
  whatever is *running* — a pomodoro, then a timer — and on the calendar otherwise.
- **Back peels the two modes before the panel.** `IslandService.back()` closes the alarm form, then
  the note editor, then the panel: backing out of a half-written alarm lands on the alarm list
  rather than throwing the panel away with it. Pages are *not* a level — a pager is not a stack.

**Nothing in the panel counts ticks.** Every running thing stores the wall-clock instant it ends at
and subtracts (`remaining = endAt - Date.now()`), with a single-shot timer armed at that instant
that re-checks the clock when it fires and re-arms if it was early. So lag, a busy shell and a
suspend change nothing about the answer, and the per-second pulse is only a repaint. That pulse is
*asked for* by whoever is counting and handed straight back (`ClockService.wantSeconds`, counted
rather than flagged), so with the panel closed and nothing running the shell has one 5s tick and no
second hand at all.

- **The calendar is always six rows**, whatever the month needs: February on a Monday fits in four
  and a 31-day month on a Sunday needs six, so a grid that sized itself would change the panel's
  height as you paged through the year. Weeks start Monday (written down, not asked of the locale,
  so the weekday letters and the day arithmetic cannot disagree). The shown month is `today` plus an
  *offset*, never a stored date — which is what keeps it correct in a shell that has been running
  past midnight and past the end of a month. `ClockService.todayKey` is a string so that forty-two
  cells re-evaluate when the day changes rather than twelve times a minute.
- **The pomodoro is a sequence, and the sequence is the technique's**: a finished focus session
  credits a marker and starts the break *immediately* (a break you have to press play for is a break
  you skip), while a finished break stops and waits, because going back to work is a decision.
  Every fourth focus leads to the long break; completing it closes the cycle. A *skipped* session is
  not credited and the phase it lands on waits — and `nextPhase` needs `credited > 0`, because zero
  is divisible by four and skipping the first session of the day handed out a long break.
- **The timer** has presets that set *and* start (a preset is the whole gesture), and `resume()` is
  separate from `start()` on purpose: resuming through `start()` redefines the length, which made the
  ring snap back to empty every time it was unpaused.
- **The world clocks are a list you can edit**, not `Config.worldClocks` — that entry is the *seed*
  for a first run and the page owns the list from then on (`worldclocks.json`, the same fixed state
  directory the alarms and tasks use). The plus opens a **search** over the zone database rather
  than a drill through continents: six hundred zones deep, three of them are the ones anybody
  wants, and typing "tokyo" is one gesture where Asia → T → Tokyo is three. The catalogue is listed
  on first ask rather than at startup, and `posix/`, `right/` and `SystemV/` are excluded — left
  in, it is 1749 entries and a search for "york" answers with America/New_York three times
  (measured: 1749 down to 553). Every row carries its own delete, because a list you can add to is
  a list you can get wrong.
- **World clocks resolve IANA zones to UTC offsets with one process an hour**, because the QML
  engine has no `Intl` — measured: `typeof Intl` is `undefined`, `toLocaleString`'s `timeZone`
  option is ignored, and `Qt.formatDateTime` only formats local time. The probe takes the first of
  `$TZDIR`, `/etc/zoneinfo`, `/usr/share/zoneinfo` that exists: on this machine TZDIR is unset and
  the database is `/etc/zoneinfo`, so `TZ=Asia/Tokyo date` answered `+0000` for every city until it
  did. A city's time is then `now + (itsOffset - ours)` and formatting the shifted instant costs
  nothing.
- **The weather is one `curl` to Open-Meteo every fifteen minutes**, parsed in QML. Open-Meteo
  because it is the one forecast API that needs no key — a key committed to a Nix checkout is a key
  in the world — and over `curl` because a Quickshell singleton has no networking worth relying on
  and every other outside fact in this shell already arrives through a `Process`. One request for
  current, hourly and daily, since three narrower ones would be three round trips for one view.
  WMO condition codes are collapsed to a glyph and a word in `describe()`; the standard
  distinguishes slight from moderate drizzle and a 24px glyph cannot.
- **The last reading is cached to `weather.json`**, which is the one place this shell persists what
  the *network* said rather than what the user wrote. What it buys is the first frame: the island's
  pill shows the temperature, and a fresh shell would otherwise draw a dash there for as long as
  the fetch takes, and for the whole session with no route out. The *response* is cached verbatim
  beside the moment it was taken, not the parsed reading — so `apply()` is the only thing that has
  ever turned a response into a reading, and the hourly strip is re-cut against *now* on the way
  back in. Past `Config.weatherStaleMinutes` the page says the age in amber and the pill dims:
  silently showing six-hour-old numbers is the one failure mode a cached reading has.
- **Sticky notes are a grid, not a list**, and that is the decision worth defending: the task list
  one tab over is already a column of single lines with a check on each, so a note drawn as a row
  would make the two pages the same page with different services behind them. **A new note is a
  real note with a real id from the moment the plus is pressed** — there is no draft held somewhere
  and committed later, so the editor has one code path instead of a new-note one and an
  existing-note one that must agree about every field. An empty note is then just an empty note,
  discarded by `tidy()` on the way out, which is what keeps a mis-pressed plus from leaving litter.
- **The note editor saves on a 500ms debounce and again on every route out**, and all the routes
  end at one property: `ClockPanelService.noteOpen`. The bar's tick, the island's back gesture, a
  page change, the panel closing and the IPC all move it, and `ClockNotes.onOpenIdChanged` is the
  only thing that flushes the field and tidies. A second close path is how an editor comes to save
  on one way out and not another.
- **Alarms compare against the wall clock** and ring anything due between the last check and now, so
  a machine that slept through 07:30 rings on resume (`Config.alarmCatchUpMinutes` bounds how late
  is still worth it). The checked moment is not persisted — a machine that was *off* did not miss an
  alarm — and `lastFired` is a minute key, which is the whole of "never twice in the same minute".
  It survives the on/off switch both ways, because clearing it on enable let a toggle inside the
  ringing minute ring again.
- **Tasks and alarms persist to `Config.cosmosStateDir`** (~/.local/state/cosmos), a *fixed* path and
  not `Quickshell.stateDir`, which is hashed per config path: running this shell by path instead of
  by name would hand it a different, empty list. Never the config directory, which is a live-edited
  Nix checkout. Both parse on the file's own `loaded` signal — `FileView.reload()` is asynchronous,
  so parsing straight after it reads the copy already in hand, one call behind, every time. A
  missing file is the ordinary first run; a corrupt one starts empty and says so once; every field
  is validated, so one bad row cannot take the list with it.
- **A text field inside the panel counts as the island holding the keyboard**
  (`IslandModule.keyboardActive` reads `clockView.inputFocused` alongside the launcher's). Reading
  only its own key handler, the island would conclude it had lost the keyboard while you typed and
  start asserting Exclusive focus, which costs the pointer client-wide. The alarm form and the note
  editor take focus when they open, because pressing a plus is an unambiguous "I am writing
  something"; the task input does not, because that page is one tab of eight and grabbing the
  keyboard on arrival would take the arrow keys off the rail the moment you landed on it.
- **`ClockIndicator` is the clock and everything the panel has to say while it is shut, as one
  widget.** The time, then a chip per live thing: a ringing alarm, a pomodoro, a timer, an alarm
  that is merely *coming* (the only one with a threshold — `Config.alarmImminentMinutes`, 90 —
  because an alarm set for tomorrow morning is a setting rather than a state), what is left on the
  task list, and the weather. The pomodoro and the timer show **together**: they are not
  alternatives, and picking one made a timer set thirty seconds ago disappear behind a focus
  session.
- **They sit on one shared capsule, and that is the point of the widget.** They were four separate
  indicators beside the time, which had two problems: four chips' worth of padding is most of the
  pill before the status and connectivity groups get any, and *nothing said they went to the same
  place*. Clicking the weather and clicking the timer both open the clock panel, on different tabs
  — exactly the relationship the tab rail makes obvious one level down and that four loose widgets
  in a row make invisible. The capsule is the statement; it brightens as a whole on hover, so three
  chips that respond as one object are plainly one object. This is the third application of the
  move `SystemStatusIndicator` and `ConnectivityIndicator` already make, and the first where the
  grouping matters more than the saving.
- Chips come and go as things start and finish, so the **weather is last**: a readout that is
  permanent belongs outside ones that are not, or it shifts every time a timer ends. A countdown
  gets a ring instead of a glyph (a duration has something to be a fraction of; a temperature does
  not), a ringing alarm pulses, a stale reading dims, and the task chip is a *count* rather than a
  bar — the panel's page has the bar, and the question out here is "is there anything".
- **Three alerts, at the priorities the events deserve.** A finished timer and a ringing alarm are
  critical — you asked to be interrupted at a moment — while a pomodoro phase change is normal,
  because it is a rhythm you are expecting. Each sends a desktop notification through
  `NotifyService` (`notify-send`, with libnotify in the shell's own packages), and each has an
  `alert-*` IPC so the card can be seen without waiting for the event.
- IPC: `clock open|close|toggle|page|view|next|previous|month|alarmForm|note|state` drives the
  panel (`clock note 3` opens that note's editor, `clock note 0` closes it), `timer`, `pomodoro`,
  `alarm`, `tasks`, `notes`, `weather` and `worldclock` drive their services — `notes write "…"`
  adds and fills in one call, because `notes add` only answers with an id — and the probes worth
  knowing are `alarm rewind <minutes>` (pretend the last check was that long ago, which is how the
  catch-up path is exercised without suspending the machine), `timer finish`, `pomodoro finish` and
  `alarm test`.

### A capture takes the island's home position

While `RecorderService.recording` is true, `IslandService.views` reads
`["recording", "applications", "workspaces"]` instead of `["default", …]`, and `RecordingView`
holds cell 0. Two things per capture and no more: a red `IconButton` whose glyph says what is being
captured (`video`, `mic`) and whose tint pulses while it runs, and the elapsed time beside it. The
button is the control — it opens the control centre's Tools page, where the stops are — and the
glyph is the label, because a `mic` next to a running clock does not need the word "Audio" under it.
It reports and it points; there is no stop button on it, because the island's resting position is
exactly where a stray click lands.

The view carries `trailingPadding` of its own on top of the slot's. The pill pads both sides
equally and the two sides are not equal: the button is a filled circle that reads as its own edge,
while the clock ends in a bare figure, so the same gap looks tighter after the last digit than
before the first. It is carried as width the row does not use — the row anchors left, the view is
centred in the pill — so the slot stays the only thing that knows about padding (DI-017).

**A substitution, not a fourth entry, and that is the whole design.** `viewIndex` is an index into
`views`, so an entry *appearing* mid-session would move the view out from under whoever was parked
on it — start a recording while on workspaces and the island would have slid to applications.
Swapping cell 0 keeps the length at three: the index still means what it meant, the conveyor does
not move, and the slot in that cell is simply a different one (`ViewSlot.cycleMember`). Scrolling
away from a capture slides exactly as it always did, because `recordingSlot` is a cycle member and
not an overlay; the only transition that is new is the hand-over between the two views sharing the
cell, and neither of them moves for it, so it cross-fades.

**The cost, which is the thing to revisit first if this ever feels wrong:** the default row — clock,
tray, media, status, notifications — is not in the cycle while a capture runs. That is what
"the recording view replaces it" means.

`CaptureIndicator` is gone, and it had to be: it was only ever visible while something was
recording, which is now precisely when `DefaultView` is not on screen. The view does what it did
with room to spare.

**Elapsed time is `RecorderService`'s, and it is timestamps rather than counters** — `Date.now()`
at the start, arithmetic against the wall clock whenever something asks, so a late tick cannot make
it drift (the same shape as `TimerService`'s countdown). The second hand is
`ClockService.wantSeconds()`, taken while recording and handed back after, so the shell's 1s pulse
does not run for a capture that is not happening. A paused audio capture freezes its readout:
SIGSTOP means the WAV stops growing, and `audioPausedTotal` keeps the number honest about what is
actually in the file. The timestamps are written from handlers on the session flags, never from
`start()`/`stop()`, because a recording ends several ways nobody asked for — the process exiting,
slurp cancelled, `wf-recorder` missing, the watchdog — and all of them land on the flag.

Verified live, against a real `pw-record` session: `island activeView` reports `recording` the
moment a capture starts and `default` the moment it stops; cycling goes
recording → applications → workspaces → recording; the counter froze at `00:33` across two captures
ten seconds apart while paused and resumed *at* `00:33`; `islandDebug ring` finds the button as a
ring target. Two things to know before measuring this yourself: a QML hot reload tears down the
`Process`, so an edit mid-test ends the recording you were watching, and the pale outline around the
button in a screenshot is the *selection ring* — the island was still holding the keyboard — not a
border on the button.

### Keybinds go through the catalogue, not through commands

Every shell action bound in `files/hyprland/hyprland.lua` is one call —
`quickshell ipc call actions run <id>` — so a bind and the control centre's tile run the same
catalogue node. Changing where screenshots are saved is one edit in `ActionsCatalog.qml` and none in
the compositor's config, and `quickshell ipc call actions list` prints every id a bind can use.
`run` declines an action that is not `ready` rather than doing half of it, so a bind for a tool that
is not installed does nothing instead of failing halfway.

| | |
|---|---|
| `Print`, `Shift`/`Ctrl`/`Alt+Print` | screenshot in the set area; region, window, fullscreen |
| `Super+Shift+S` | screenshot region (the chord every other desktop uses) |
| `Super+Shift+R` / `+A` | screen recording, audio recording — start *and* stop |
| `Super+Shift+O` / `+P` / `+D` | OCR, colour picker, dictation |
| `Super+Escape` | the power group |
| `Super+Shift+Escape` / `Super+Ctrl+Escape` | lock, suspend |
| `Super+Ctrl+Shift+Q`/`R`/`P`/`B` | log out, reboot, shut down, hibernate |
| `Super+Shift+T` / `Super+Ctrl+T` | touchpad, touchscreen |
| `Super+Shift+N` / `Super+Ctrl+N` | night light, do not disturb |

- **The four destructive power actions are a three-modifier chord on purpose.** The catalogue marks
  them `kind = "confirm"`, which in the panel is a press-and-hold, because each throws away unsaved
  work and the hold *is* the confirmation. A single keypress walks past that;
  `Super+Ctrl+Shift` is the keyboard's equivalent — not a chord you hit on the way to something
  else. Do not "simplify" these to one modifier.
- **Check for collisions by expanding the loops, not by reading.** Lock was `Super+L` first, which
  is *already* window-focus-right: the `hjkl` loop near the top of the config binds h/j/k/l
  alongside the arrows, so it would have locked the session instead of moving focus. The loops
  generate `Super+{arrows,hjkl}`, `Super+Ctrl+{arrows,hjkl}`, `Super+Shift+Ctrl+{hjkl}` and
  `Super+{0..9}` / `Super+Shift+{0..9}` — none of which appear as literal strings to grep for.
- **`hyprctl binds` cannot show you what a Lua bind runs**: every one reports
  `dispatcher: "__lua"` with an opaque `arg` index. The `description` field is the only thing that
  identifies them, which is why every bind here has one — and why they are prefixed
  (`Capture:`, `Power:`, `Input:`, `Setting:`) so the whole set can be listed in one filter.
- **Only the things worth a key are bound.** Every other action is one `Super+/` away by name, which
  beats a chord nobody remembers.

### Turning this machine's input devices off

`InputDevicesService` disables the touchpad and the touchscreen through the compositor — the
equivalent of `swaymsg input <id> events disabled`, which is where this machine's owner did it
before Hyprland. Nothing touches sysfs, unbinds a driver or needs a privilege: the compositor holds
libinput's handle on the device, so the compositor is what can stop it delivering events.

**The two halves go in through different doors, and that is the thing to know.**

| | |
|---|---|
| touchscreen | `hyprctl eval 'return hl.config{ input = { touchdevice = { enabled = … } } }'` — a **global** option, and readable back |
| touchpad | `hyprctl eval 'return hl.device{ name = …, enabled = … }'` — **per device**, and not readable back |

There is no `input:touchpad:enabled` (checked against this build's own option list: the
`input:touchpad:*` family covers natural scroll, tap behaviour and the rest, and `enabled` is not in
it), so a pointer has to be addressed by name. A touch device does not: `input:touchdevice:enabled`
is global, which also means it covers a touchscreen plugged in later with no probe involved.

Three more obvious forms all fail on a Lua-configured Hyprland, and are worth not re-discovering:

| | |
|---|---|
| `hyprctl keyword device[<name>]:enabled false` | "keyword can't work with non-legacy parsers. Use eval." |
| `hl.config{ device = { … } }` | "unknown config key 'device.<name>.enabled'" |
| `hl.device{ … }` via `Hyprland.dispatch` | "expected a dispatcher (e.g. hl.dsp.window.close())" |

Quickshell's `Hyprland.dispatch` wraps what it is given in `hl.dispatch(<string>)`, which wants a
*dispatcher* — so a config call has to go out as a process.

- **A runtime `eval` really does apply, and here is how that was established** — it matters, because
  the touchpad half cannot be read back and would otherwise be an act of faith.
  `hl.device{ name = "power-button", kb_layout = "de" }` through `hyprctl eval` changed that
  keyboard's `active_keymap` in `hyprctl devices -j` from "English (US)" to "German" immediately,
  and back. So an eval re-runs Hyprland's apply-device-configs pass rather than only storing a value
  for the next reload, and that pass is what `enabled` rides on.
- **The touchscreen half is verified every time it is written.** The service follows each successful
  eval with `hyprctl getoption input:touchdevice:enabled -j` and publishes what the compositor
  answered (`screenInputApplied`, `screenInputAgrees`, and `applied` in `input-devices state`),
  warning on a mismatch. Measured in both directions through the live shell: asking for off reports
  `bool: false`, asking for on reports `bool: true`, and `agrees` stayed true.
- **The touchpad half cannot be.** `hyprctl getoption device:<name>:enabled` answers "no such
  option" under the Lua config manager even for a device config that has just been accepted and
  applied, and `hyprctl devices` lists *known* devices rather than enabled ones. `touchpadVerified`
  is published as `false` so a control can say so; the only confirmation a disable took is the pad
  going quiet under a hand, which means **asking the person at the keyboard** rather than injecting
  a pointer event to find out.
- **The device names are discovered, not written down.** They are per-machine:
  `elan0712:00-04f3:30fd-touchpad` and `elan-touchscreen` here. `hyprctl devices -j` lists them, a
  touchpad is a *mouse* to libinput told apart by its name ending in "touchpad", and the touchscreen
  is whatever is in the `touch` array.
- **Neither flag is persisted, deliberately.** Switching off the pointer you would use to switch it
  back on is a real trap, so the escape hatches are stacked: `Super+Shift+T`, the island's keyboard
  ring reaching the tile, and a shell restart — which leaves both devices at whatever the
  compositor's own config says, i.e. enabled. A flag that survived a restart would turn a misclick
  into a login problem.

### Backdrop

`IslandDim` is a separate full-screen `PanelWindow` on `WlrLayer.Top`, mapped only while pinned,
whose mask is the backdrop rect when active and an empty `Region` during the fade-out. Its
`MouseArea` calls `IslandService.hide()`. It is correct, and it **never receives the click**, because
the island's `Exclusive` keyboard focus suppresses pointer delivery (DI-005).

---

## 6. Development conventions

### Existing conventions (follow these)

- **4-space indent** in `modules/`, **2-space** in `config/Config.qml`. Match the file you are in.
- **Comments explain *why*, in prose, often several lines.** This codebase is unusually
  well-commented and the comments carry real history ("this used to pop instantly", "a resize forces
  a buffer resync"). Preserve them; if you change the code they describe, update the comment in the
  same edit. **If a comment explains a workaround you are removing, say so in the commit.**
- **State lives in `services/` singletons**, views render it. `WorkspacesView` is the model to
  follow: *"Workspace data lives in WorkspacesService; this view only renders it."* (`ActionsView`
  was the counter-example this line used to name; it is gone, and the state it held had already been
  moved to `RecorderService`/`TogglesService` by DI-016 — which is what made deleting the view a
  deletion rather than a migration.)
- **All shared constants go in `config/Config.qml`.** No magic numbers for colours, gaps, radii or
  shared durations.
- `readonly property` for anything derived; plain `property` only for genuinely mutable state.
- `id: root` for a component's own root.
- Repo rules in `RULES.md` apply: one logical change per commit, never mix a refactor with a
  behaviour change, and never edit import lists to register a module.

### Adding a cycle view

1. Create `modules/island/views/MyView.qml`. Root an `Item` exposing `implicitWidth`; copy
   `WorkspacesView`, which is the model to follow in every respect (it renders service state and
   owns none).
2. Add a `ViewSlot` in `slotLayer`, with `viewName: "myview"` and
   `implicitWidth: myView.implicitWidth`, and the view `anchors.centerIn: parent`.
3. Add `"myview"` to `IslandService.views` — that is what puts it in the scroll cycle and makes it
   peekable.
4. Add the slot to the four `Math.max` lists at the top of `IslandModule.qml`
   (`activeSlotHeight`, `activeSlotWidth`, `activeSlotPadding`) and to `IslandDebug`'s
   `slotShown`. **This is the one piece of boilerplate left** — the lists have to name every slot.
5. If the view needs its own height or padding, declare it *at the slot*:

```qml
ViewSlot {
    viewName: "myview"
    implicitWidth: myView.implicitWidth
    contentHeight: myView.implicitHeight    // optional
    horizontalPadding: 10                   // optional
    verticalPadding: 4                      // optional
    MyView { id: myView; anchors.centerIn: parent }
}
```

Then **give the slot an `id` and list it in `activeSlotWidth`, `activeSlotHeight` and
`activeSlotPadding`.** This is the one step with no symptom that points at it: those three are
`Math.max` over every slot by id, so a slot left out reports nothing and the max falls through to
*zero* while its own view is the active one. Measured when the assistant was added — the view was
shown, took the pill, and the one-visible-surface invariant held, while the pill drew 12px wide with
the content clipped out of it. Add it to `islandDebug surfaces` too, so the next one is visible from
outside.

Do **not** add a special case to the panel's geometry — that was DI-017.

For a **non-cycle overlay** (like status, speech or the assistant), do *not* add it to `views`. Add
a flag to `IslandService`, fold it into the derived `view` priority chain, and make sure
`overlayActive` on `ViewSlot` accounts for it — a surface that forgets to claim the pill is a surface
that shares it, and the default view keeps drawing through and taking clicks. You do not need to
touch `distance`: overlays stay at position 0 and cross-fade, which is what `shown` handles.
Encoding "hidden" as a position is the mistake that produced DI-001. If the surface is also a
*panel* (tall enough that a capsule radius would round it into an oval), add it to `panelShape` and
`panelCorner`; a compact row like the assistant's belongs in neither.

**Session state belongs in a service, not the view** — see `RecorderService`/`TogglesService` and
DI-016. A view may be unloaded; a session must not be.

### Adding an alert

Two files, no plumbing:

1. Create `modules/alerts/views/MyAlertView.qml`: an `Item` holding a `Component` for the card
   content (reuse `LevelCard` or `StateCard` where they fit), a
   `Component.onCompleted: AlertService.register("my-alert", myCard, AlertService.normal)`, and
   whatever watches the state and calls `AlertService.push("my-alert")`.
2. Add `MyAlertView {}` to `modules/alerts/AlertsModule.qml`.

Conventions that matter here:

- **Priorities**: `critical` (0, 7000ms), `normal` (1, 4000ms), `low` (2, 2500ms). Max 4 cards.
- **Pushing an already-showing key revives it** (fresh lifespan) rather than stacking a duplicate —
  that is how OSDs that keep refreshing work.
- **Distinguish a state from an event.** Nearly every alert needs a settle guard so the *first*
  sync after startup (or a device switch) does not pop a card. `VolumeView` is the reference
  implementation: a `settled` flag, a 300ms `settle` timer armed on readiness, and a 100ms
  `announce` coalescer for bursts. `AlertsModule` additionally suppresses all pushes for the first
  8 seconds.
- **A card the shell's own UI would duplicate must be suppressed, not pushed.** The OSDs watch
  their device rather than the keybind that moved it, which is what makes a keybind, `wpctl` and an
  application all pop the same card — and it is also why a control centre slider used to pop one
  over the panel the user was already watching. A control that writes a level calls
  `AlertService.suppress(key)` as it writes (`ControlView`'s three sliders and two mute toggles do),
  which drops that key's pushes for `suppressWindow` (600ms) — long enough for the device's round
  trip plus the view's 100ms coalescer, and re-armed by every step of a drag. Nothing suppresses on
  a keybind's behalf, so keybinds keep their OSD.
- Add an `alert-<name>` IPC function so it can be fired without the hardware.

### Implementing animations consistently

**Every animation names a duration token and an easing token from `Config`. No literals, and never
rely on the default easing.** The tokens are named for what the motion *means*:

| Token | ms | For |
|---|---|---|
| `durationReactive` | 80 | audio-rate motion (the media card's spectrum bars) |
| `durationInstant` | 120 | press feedback |
| `durationQuick` | 150 | hover tints, small state changes |
| `durationSmooth` | 200 | opacity fades, icon rotation, submenu widths |
| `durationStandard` | 250 | panel morphs and view transitions (alias: `animationDuration`) |
| `durationReveal` | 600 | one-shot reveal sweeps (gauges, rings filling from empty) |
| `durationPulse` | 600 | one half-cycle of a looping pulse |
| `durationAmbient` | 7000 | artwork rotation |

`easingStandard` (`OutCubic`) for everything one-shot; `easingPulse` (`InOutSine`) for loops.
`durationReveal` and `durationPulse` are both 600 deliberately — different meanings, may diverge.

Check the convention holds:

```sh
grep -rhoE "duration: [A-Za-z0-9_.]+" modules/ | sort | uniq -c   # tokens only
grep -rhoE "easing\.type: [A-Za-z0-9_.]+" modules/ | sort | uniq -c
```

Three hard rules, each earned:

- **Never animate `implicitWidth`/`implicitHeight`** — animate the explicit size and leave the
  implicit one as a stable layout input (DI-020).
- **Never make a layout input a function of an animated value** (DI-004).
- **Do not use `SmoothedAnimation` with `duration`/`easing.type`** and expect them to apply; it is
  driven by `velocity`, so those are silently ignored.

### Pitfalls — read before changing input, layout or animation

1. **`enabled: false` does not take a subtree out of the input path.** Measured: descendant
   `MouseArea`s stay effectively enabled under a disabled ancestor and keep owning pointer input
   (DI-008) — Qt's effective-enable propagation early-returns on a subtree that already matches the
   new value, so descendants with their own `enabled` bindings can be left enabled. Use
   `visible: false`, or unload it. Keep `enabled` as the *semantic* gate; never rely on it for
   input isolation, and never assert an input invariant against it.
2. **`opacity: 0` hides rendering, not input.** Same thing from the other direction. An
   opacity-0 subtree is fully interactive.
3. **Hover is single-winner.** Any hover-accepting `MouseArea` above your control takes its hover.
   Check what is layered over you before concluding your handler is wrong.
4. **The input region (`mask`) is correct.** Two investigations have blamed it wrongly. Measure
   before touching it (DI-019), and keep `Region { item: ... }` rather than hand-rolled geometry.
5. **Nothing inside the pill may draw outside it** — the pill's clip is the only containment, and it
   is already compromised for one view (DI-013).
6. **Resizing the window mid-animation stutters everything.** The height must be constant across a
   transition — verify with `island-probe.js notify` / `watch`, not by eye. Anything that feeds the
   window height must measure from `stacksTop` and the stack tops derived from it, never add a
   surface height a second time.
7. **A QML hot reload does not recreate the Wayland surface or its input region.** Restart Quickshell
   fully before concluding anything about input.
8. **`mapToItem()` and `repeater.itemAt()` are not reactive.** Bindings that use them need a
   `layoutTick`-style dependency, which is why those counters exist.
9. **Views are never destroyed.** Anything you store in a view persists for the session — and will
   silently break if views ever become unloadable (DI-016).
10. **`pillOpen` is true for the island's whole visible life.** An `enabled: !pillOpen` guard means
    "never, while the island is open" (DI-018).

---

## 7. Known issues and limitations

The seven reported issues reduce to four architectural causes:

| Cause | Summary | Issues | State |
|---|---|---|---|
| **A** | Three mutually exclusive surfaces stacked in one pill, hidden by opacity only, so hidden ones intercept input | DI-006, DI-007, DI-008, DI-009 | **fixed** (phases 1 and 3) |
| **B** | Tooltips lived inside the clipped panel, so clipping was switched off for the status view | DI-001, DI-012, DI-013 | **fixed in phase 3** |
| **C** | Size targets derived from animated or stepped values | DI-002, DI-003, DI-004, DI-010, DI-020 | **fixed** (phases 2, 5, 7) |
| **D** | Input mode conflated into one `pinned` flag; the island's own gestures disabled while open | DI-005, DI-011, DI-018 | **fixed in phase 6** |

**All seven reported issues are fixed.** What remains open:

- **DI-014** — no transition-complete signal; six `duration + 20` timers stand in for one. **Left
  open by decision** — replacing them was considered and declined (the timers are robust precisely
  because they are unconditional). The reasoning is in §8.
- **DI-021** — `FIXED`. The notification delegates it was reported against were rewritten and no
  longer warn; the same teardown dereference had reappeared in the Wi-Fi and Bluetooth pickers and
  is now guarded there. Verified by driving both pickers and the notification centre over IPC with
  a clean log.
- **DI-022** — a `modules/common/` edit reloads but runs the *previous* file. Tooling, not the
  island, and upstream: a `qmldir` was tried and makes no difference. Workaround in §9.

**Three fixed failure modes worth knowing, because they were all misleading:**

- **DI-008** — hidden surfaces owned pointer input over the right half of the pill, in every view.
  If a control stops responding, run `node scripts/island-probe.js surfaces` first.
- **DI-011** — `Exclusive` keyboard focus suppresses pointer input for the whole client, not just
  the focused surface. That is why pinning and keyboard navigation are separate modes.
- **DI-019** — the Wayland input region was blamed twice and was correct both times.

### Framework-specific quirks worth knowing

- **`WlrKeyboardFocus.Exclusive` suppresses pointer delivery** to the surface *and* to lower
  surfaces of the same client, on Hyprland 0.56.2. Quickshell documents only the keyboard effect.
  `OnDemand` grants keyboard focus on *click*, so a surface opened by a keybind never gets it.
- **Qt effective-enable propagation early-returns** when a subtree already matches the new state, so
  independently-bound descendants can be left enabled under a disabled ancestor.
- **Qt periodically re-validates hover** for every handler in the window, at the last known pointer
  position, whenever sibling content relayouts. Code that binds visual state directly to a raw hover
  signal will flicker; `MetricGauge`'s 200ms grace timer exists for this.
- **Quickshell `Region`**: `item:` tracks geometry automatically and is what you want; hand-rolled
  `x/y/width/height` regions sometimes need `changed()` emitted manually, which is why an earlier
  workaround failed to commit new input regions.
- **An `Icon` given a `Qt.alpha(...)` colour draws nothing at all.** `Icon` substitutes the colour
  into the SVG *as text* (`#{color}` → `color.toString()`), and a colour with alpha stringifies to
  the 8-digit `#AARRGGBB` form, which the renderer does not take — so every stroke in the file is
  dropped and the icon comes back blank. It fails silently and it fails *invisibly*: measured on
  the wallpaper grid's Random tile, where `islandDebug scene` showed the `Icon` and its `Image`
  present, visible, 20×20, correctly centred, and drawing an icon-shaped nothing. **Dim an icon
  with `opacity`, never with an alpha colour.** Two call sites still do it and are presumed blank
  for the same reason, both in states that are rarely on screen — which is why nobody noticed:
  `MediaView`'s disc placeholder (only while album art is missing) and `NotificationPanel`'s
  bell-off (only with the centre empty).
- **`mask` is input-only** and does not clip rendering.
- **A cursor warp delivers enter/leave but not motion within a surface** — relevant when testing
  hover programmatically.
- On this Hyprland build the config is Lua, so `hyprctl dispatch movecursor X Y` is a **syntax
  error that fails silently**. Use `hyprctl dispatch 'hl.dsp.cursor.move({x=X,y=Y})'` (absolute).
- Qt reference for hover and overlapping pointer areas:
  [MouseArea](https://doc.qt.io/qt-6/qml-qtquick-mousearea.html),
  [Item](https://doc.qt.io/qt-6/qml-qtquick-item.html),
  [Repeater](https://doc.qt.io/qt-6/qml-qtquick-repeater.html).

---

## 8. Refactoring status

**Current state: complete.** All eight phases have landed and §2–§8 above describe the result.
All seven originally reported issues are fixed, along with DI-008 through DI-020.

| Phase | State |
|---|---|
| 0 — debug IPC + probe tooling | **done** |
| 1 — one surface at a time | **done** — DI-006/007/008 |
| 1b — session state into services | **done** — DI-016 |
| 2 — window height | **done** — DI-003/010 |
| 3 — overlay layer, one tooltip | **done** — DI-001/009/012/013 |
| 4 — two explicit axes (scoped down) | **done** — lifecycle rewrite declined, see DI-014 |
| 5 — panel/content split, pre-resolved targets | **done** — DI-004/017/020 |
| 6 — input mode, gestures | **done** — DI-005/011/018 |
| 7 — animation vocabulary, guards | **done** — DI-002/015 |

**Still open by decision: DI-014** (no transition-complete signal; six `duration + 20` timers).
Replacing them was considered and declined; the reasoning is kept here so it is not relitigated
without new information:

- The timers work, and their robustness is precisely that they are unconditional. One fires after
  `duration + 20` whatever else happened, so the pill always parks, the backdrop always unmaps and
  the reserved height is always released.
- The replacement — deriving "the transition finished" by watching animated values converge on
  their targets — adds a failure mode the timers do not have. If a value never settles exactly the
  signal never fires and the pill never parks, which is a worse bug than the one being fixed.
- Nothing user-visible hangs on it. Every reported issue that did trace partly to the missing
  lifecycle (DI-001's desynchronised position and opacity, DI-004's late size target) was fixed
  directly instead, by making the panel clip and resolving size targets up front.

Genuinely unaddressed: interrupting a transition mid-flight is emergent rather than defined, and
`AlertCard.removeTimer` and `IslandService.resetView` still carry hand-written guards for exactly
that. Revisit if a bug actually traces here — that is the evidence this currently lacks.

Also open: DI-022 (a hot-reload tooling quirk, not the island).

### Decisions already made

| Decision | Reasoning |
|---|---|
| `enabled: false` is not an acceptable way to deactivate a subtree; use `visible: false` or unload | Measured in DI-008 |
| The devicePixelRatio input-region hypothesis is rejected | Measured in DI-019 |
| Panel clipping is non-negotiable; anything that must escape goes in an overlay layer | DI-001 is caused by relaxing it |
| The alert subsystem is not being restructured | It is well separated and healthy |
| The three-piece pill background is kept verbatim | It solves a real problem, documented in place |
| Pinning splits into two modes: *pinned* (pointer-live, `OnDemand`, dim, backdrop dismisses) and *keyboard mode* (`Exclusive`, explicit entry); `criticalOpen` becomes a third case | Pointer and keyboard are mutually exclusive under one `WlrKeyboardFocus` value (DI-005) |
| Panel width animates straight to the incoming surface's width in both directions; outgoing content is clipped | Makes expansion and contraction the same operation (DI-004) |
| The status view stays an overlay, out of the scroll cycle | Deliberate interaction design — so the surface/conveyor split must keep a first-class overlay path, not treat overlays as a special case to be removed |
| Tooltips hide on transition start, re-arm on finish | The described control is moving away |
| The animation vocabulary sweep lands last, in its own commit | It must cover whatever the earlier phases write |

### Open decisions

None outstanding. All five design questions were settled on 2026-12-02; the decisions they
produced are recorded in §8 below.

### Deprecated patterns and their replacements

Nothing is deprecated yet. When the refactor lands, this table records each retired pattern and what
replaced it, so future work does not reintroduce it.

| Pattern | Replaced by | Phase |
|---|---|---|
| Hiding a pill surface with `opacity: 0` + `enabled: false` | `visible: active \|\| opacity > 0.001` on each surface; `enabled` kept only as the semantic gate | 1 |
| Asserting an input invariant against `enabled` | Assert against `visible` — effective-enable does not reliably propagate (DI-008) | 1 |
| Throwaway probes added to the island's own `IpcHandler` for each investigation | The permanent `islandDebug` target + `scripts/island-probe.js` (§9) | 0 |
| A `Tooltip` that fills its host and carries a hover `MouseArea` | Zero-sized `Tooltip`; one `HoverHandler` attached to the host in `Component.onCompleted` | 3 |
| A per-Tooltip bubble reparented to the window on show | One `TooltipService` request + one bubble in `OverlayLayer` | 3 |
| `pill.clip` switched off so a child can draw outside the panel | `clip: true` always; anything that must escape goes in `OverlayLayer` | 3 |
| Session state owned by a view (`ActionsView`) | `RecorderService` / `TogglesService`; views render, services own | 1b |
| `ViewSlot.distance` returning a sentinel position (`2`) to mean "hidden" | `cycleMember` / `overlayActive` / `shown` as separate properties; `distance` is only a position | 4 |
| Panel size from `max(over slots: |distance| < 1 ? w : 0)` | `activeSlotWidth`/`Height`/`Padding` from the active slot's declared metrics | 5 |
| The panel reaching into `statusView` for its own geometry | The `ViewSlot` metrics contract (`contentHeight`, `horizontalPadding`, `verticalPadding`) | 5 |
| `alertShift` added on top of `maxPillHeight` | `stacksTop`, the single source of truth for both the window height and each floating stack's `y` | 2 |
| `pinned` meaning "held open + dim + keyboard" | `pinned` (pointer-live) and `keyboardMode` (`Exclusive`) as separate modes | 6 |
| Gesture handlers guarded `enabled: !island.pillOpen` | One unguarded `MouseArea` below the pill | 6 |
| Hard-coded animation durations and bare (Linear) easings | `Config` duration/easing tokens; every animation names both | 7 |

### Maintaining these documents

- A new bug → a new `DI-NNN` in the issue tracker, with observed/expected behaviour, the diagnosis,
  and how the fix was verified. Never reuse an ID.
- **An issue moves to `FIXED` only after runtime verification**, never because a change was expected
  to fix it.
- An architectural decision → the log in §8 here.
- A structural change → update §2–§5 of this guide in the same commit. A guide that describes an
  architecture the code no longer has is worse than no guide.

---

## 9. Debugging the island

`modules/island/IslandDebug.qml` exposes read-only runtime introspection on the `islandDebug` IPC
target, and `scripts/island-probe.js` wraps it with the recipes that actually catch island bugs.
**Use these before forming a hypothesis.** Two separate investigations into island input problems
reached the wrong conclusion for want of measurement (DI-019).

```sh
node scripts/island-probe.js surfaces        # assert the one-visible-surface invariant
node scripts/island-probe.js hover           # who owns hover across the default view
node scripts/island-probe.js hover status    # ... across the status view
node scripts/island-probe.js scene 320 26    # full item stack at a window point
node scripts/island-probe.js geom            # window/panel/transition geometry
node scripts/island-probe.js cycle           # grow vs shrink symmetry (DI-004)
node scripts/island-probe.js notify          # surface resize during a toast (DI-003)
node scripts/island-probe.js watch 40 25     # sample geometry over time
```

Raw IPC, if you want it directly:

```sh
quickshell -c default ipc call islandDebug geom
quickshell -c default ipc call islandDebug surfaces
quickshell -c default ipc call islandDebug scene 320 26
quickshell -c default ipc call islandDebug bounds someObjectName
quickshell -c default ipc call islandDebug ring
```

`ring` is the keyboard walk of whatever surface is showing: every target in order, its geometry in
the *panel's* coordinates, the opt-ins it declares, and which one is selected. It is a fresh walk
rather than a readback of `keyboardItems`, which is only refreshed while the island actually holds
the keyboard — so the ring can be measured without the probe taking focus off whatever the user is
typing in, which is the only way to check keyboard navigation at all in a headless session (sway
with no input devices never grants keyboard focus, so `handleKey` is unreachable there). It reports
the same geometry `moveSpatial` reads, so "why did Right go there?" is answerable by re-running the
scoring against this output instead of by pressing keys and watching.

### Things to know before you trust a measurement

- **`IslandDebug` takes its payload as functions, not bound object literals.** `describeState`,
  `describeSurfaces` and `describeRing` are functions `IslandModule` supplies, called on demand. A bound literal
  over that many live properties closed a binding loop through the island's layout, and the warning
  then sat in the log hiding real errors (DI-035). A debug probe must add no bindings to the thing
  it observes.
- **`IslandDebug` is a `Scope`, not an `Item`, and must stay that way.** During the investigation a
  full-window `HoverHandler` probe was added to the island — and made the *entire* island
  hover-dead, because a `HoverHandler` sets `acceptHoverEvents` on its parent item and a
  hover-accepting item layered over content blocks everything beneath it. Instrumentation must not
  be able to affect what it measures.
- **A cursor warp delivers enter/leave, not motion.** `hyprctl dispatch 'hl.dsp.cursor.move(...)'`
  crossing a surface boundary produces a real `wl_pointer.enter`, but moving *within* a surface
  delivers no motion. So a hover reading is only valid on a fresh entry — park the cursor off the
  island first. `island-probe.js` does this for you; ad-hoc tests must do it too.
- **`hyprctl dispatch movecursor X Y` is a silent syntax error** on this Lua-configured Hyprland.
  Use `hyprctl dispatch 'hl.dsp.cursor.move({x=X,y=Y})'` (absolute).
- **`Hyprland.dispatch()` from QML takes Lua too**, for the same reason — Quickshell wraps the
  argument as `return hl.dispatch(<your string>)`. A classic dispatcher string fails as a *Lua
  syntax error*, which is easy to misread: `dispatch("focuswindow address:0x…")` dies with
  `')' expected near 'address'`. Pass the Lua API instead, e.g.
  `dispatch('hl.dsp.focus({ window = "address:0x…" })')`. The dispatchers name their own accepted
  arguments when given the wrong ones, which is the fastest way to find the right spelling.
- **`scene()` reports a unified `hover` field** — `containsMouse` for a `MouseArea`, else `hovered`,
  else `tooltipOpen`. `HoverHandler` is not an `Item` and never appears in a scene walk, so a
  component that observes hover with one must publish it as a property to be observable here.
- **Repeated siblings are told apart by their parent-relative `x`** (the status view's nine
  identically sized meters sit at 0, 46, 92, 138, 184, 230, 276, 322, 368).
- **Restart Quickshell fully** before concluding anything about input regions; a QML hot reload does
  not recreate the Wayland surface.
- **No click injection exists in this environment.** `wtype` is keyboard-only and Hyprland exposes
  no click dispatcher, so click-path behaviour has to be checked by hand.
- **The shell can be loaded in a headless compositor**, which is the way to check that a change
  loads cleanly without putting a second island on the user's screen:

  ```sh
  WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 sway -d -c /tmp/empty.conf &
  # sway names its own socket and announces it at INFO level (so -d is required):
  #   "Running compositor on wayland display 'wayland-2'"
  WAYLAND_DISPLAY=wayland-2 quickshell -p files/quickshell/default
  ```

  The island's IPC and `islandDebug` all work there. **Keystroke delivery does not**: sway grants
  layer-shell `on_demand` keyboard focus only on a click, and a headless session has no pointer,
  so the island loses the keyboard as soon as it steps down from `Exclusive` (see `focusSettled`).
  Keyboard *behaviour* therefore has to be exercised through the services directly, or by hand on
  a real session — do not conclude from a headless run that the island is dropping keys.
- **A throwaway spec file is a cheap way to exercise a service.** `quickshell -p <file.qml>` runs
  any single QML file, so a `Scope` with `Component.onCompleted` assertions against a service
  singleton tests real code with no compositor interaction. Note that `DesktopEntries` populates
  asynchronously — assert against it from a `Timer`, not `onCompleted`, or it is empty.

### Driving the island from a script

`quickshell -c default ipc call island <fn>`: `display`, `hide`, `toggle`, `cycle`, `cycleScroll`,
`peek <name> <ms>`, `back`, `interact`, `expandMedia`, `collapseMedia`, `openStatus`, `closeStatus`,
`isShown`, `activeView`, `mediaDebug`.

`openStatus`/`closeStatus` exist purely so the status view — otherwise reachable only by clicking
the compact status indicator — is testable from a script, mirroring `expandMedia`/`collapseMedia`.

`quickshell -c default ipc call launcher <fn>`: `toggle` (base view — what tapping Super calls),
`toggleApps` (Apps, kept for scripts), `toggleMode <name>` (what the per-mode Super+prefix binds
call), `open`, `close` (back one level), `finish` (the exit an activation
takes), `mode <name>`, and `state`, which returns the launcher's mode, query, selection, row count,
window offset and whether its field actually holds focus. It also returns the whole of its back
stack — `entryOpen` and `rootMode` — which is the only way to ask from outside where one Backspace
will land. `state` is the fastest answer to "why is the launcher not taking my keystrokes", and
`close` vs `finish` is how the two exits are told apart from a script without launching anything.

Two things to know before testing the launcher this way. A mode backed by an async lookup answers
*after* `query` returns — the dictionary shells out to `wn`, so activating row 0 straight away
activates a suggestion rather than the entry it has not fetched yet; poll `state` until `count`
settles. And `close` hides the island before the launcher's own flags clear: `IslandService.hide()`
defers that reset until the pill has animated out, so a `state` read in the same breath still says
`open: true`.

The shell also has ~60 IPC targets including hardware simulators (`network-sim`, `bluetooth-sim`,
`lid-sim`, `battery-sim`, `display-sim`, `critical-sim`) and one `alert-*` target per alert, which
are the best way to exercise alert behaviour. `quickshell -c default ipc show` lists everything.

### The two notification surfaces are different things on purpose

Both render `NotificationCard`, and that is all they share.

| | toast stack | notification centre |
|---|---|---|
| What it is | an alert surface floating below the island | the pill, morphed |
| Component | `NotificationToast` (sibling of `pill`) | `NotificationView` (child of `pill`) |
| Opens the island | **no** | yes (`forceVisible`) |
| Background | **none** — bare cards | full surface, header, divider, scrollbar |
| Shadow | one per card | one, the pill's |
| Width | 344 (`notificationToastWidth` = `cardWidth`) | 428 (`notificationPanelWidth`) |
| Input region | its own `Region { item: toastStack }` | the pill's `hoverCatcher` |
| Flag | `NotificationService.toastActive` | `NotificationService.panelOpen` = `island.notificationOpen` |
| Keyboard ring | **no** — it is not an island surface | yes: `activeViewRoot()` returns the panel |

The toasts are bare cards because each already has its own background, border and radius — a surface
behind them was a black box around things that already looked like cards (DI-039). The centre is the
opposite case and keeps its surface: the cards there genuinely sit *on* a panel.

### Clicking a notification: two gestures that must not compete

| Where | Click does |
|---|---|
| A collapsed group — card body, peeking stack layers, or chevron | expands the group |
| An expanded group's header row or chevron | collapses it |
| An individual notification inside an expanded group | the sender's default action (`NotificationService.activate`) |
| A toast | the sender's default action |
| An action button, the X, the chevron | its own thing — these are above the body `MouseArea` |

`NotificationCard.bodyExpands` is the switch: set, a body click fires `expandRequested()` instead
of activating. `NotificationGroup` sets it on the collapsed card only, which is what keeps the
two gestures from overlapping (DI-043).

The group also has a `MouseArea` filling its root, declared **first** so it sits under the card
and only catches the stack layers peeking out behind it. It is gated with `visible`, never
`enabled` — see §6 pitfall 1 — so an expanded group cannot swallow the gaps between its cards.

**The keyboard reaches all of the above through the same controls, minus the catch-alls.** The
centre is a ring surface, so a card's body, chevron, × and action buttons are targets by the
ordinary rule and Enter on one does exactly what a click does. The two areas that exist only to
widen a pointer target — the group's whole-stack area and the expanded header's row — take
`keyboardSkip`, because each duplicates a target standing on top of it and the ring would stop
twice for one action. Two more declarations the ring needs here, and both are about faces that stay
`visible` at opacity 0 (§6 pitfall 1 again): a group's two faces take `keyboardSkip: !root.open` and
`keyboardSkip: root.open`, so the ring follows the face the group is heading *to* exactly as the
clicks do, and a card on its way out takes `keyboardSkip: root.closing` for its whole subtree, so
nothing activates a notification that is already gone.

### Counts are circles, via `CountBadge`

`radius: height / 2` on a label-plus-padding width gives a **capsule**, not a circle: it is only
circular while the label happens to be as wide as it is tall. `CountBadge` drives its size off
the label but applies it to both axes, so a longer number grows the circle instead of stretching
it, and clamps the label at `99+` so the circle has a known largest size. Used for the header
total and a group's member count — the latter shows the **group total**, not the hidden
remainder, because a bare number reads correctly in a circle where a "+N" has to explain itself.

### `IconButton` hover is opt-in

Set `hoverColor` and the button tints on hover; leave it unset and nothing changes. The opt-in is
the point: `MouseArea.hoverEnabled` **consumes** hover (single-winner, unlike a `HoverHandler`),
and `IconButton` is used right across the island, so switching it on unconditionally would change
who owns hover in forty places. `tracksHover` (= `hoverColor.a > 0`) is what gates
`hoverEnabled`. Verified: with the panel open, only the clear-all button reports
`hoverEnabled=true`.

`island.notificationOpen` means **the centre only**. Everything it guards — the pill's size, the
conveyor's visibility, the click and wheel handlers, the keyboard ring — is about the centre. If you
find yourself wanting it to cover toasts too, re-read DI-041: that was the bug.

### Demo notifications

`scripts/notify-demo.sh` fills the notification view with a spread chosen to exercise every branch
the cards have — grouping, all three urgencies, action rows of one to three buttons, an image
preview, summary and body elision, and an app with no desktop entry (falling back to the bell badge).

```sh
scripts/notify-demo.sh            # fill the panel and open it
scripts/notify-demo.sh toasts     # three arriving toasts instead
scripts/notify-demo.sh reset      # clean slate, criticals included
scripts/notify-demo.sh count      # what the service is holding
```

Two things it had to work around, both worth knowing:

- It opens the panel **before** sending, because `shouldToast()` is false while the panel is open.
  Sent with the panel closed, most of the set would become toasts and *expire* — and an expiring
  toast calls `expire()`, which drops the notification from the tracked set, so the demo would
  delete itself after five seconds.
- `notifications clearAll` spares criticals by design, and the server is created with
  `keepOnReload`, so a critical survives both. `notifications dismissAll` is the escape hatch that
  takes everything; `reset` uses it.

### Editing shared components: force a reload

Editing anything under `modules/common/` triggers a reload that **does not use the edited file**
(DI-022). Re-measured directly: a `console.info` added to `Icon.qml` produced a
`Reloading configuration...` / `Configuration Loaded` pair in the log and then zero output, while
the same build after `touch shell.qml` logged it 130 times, once per `Icon` in the scene. So the
watcher is not blind — it fires, and the reload serves the previous contents of that file.

Giving `modules/common/` a `qmldir` was tried as a fix and does not change it: with all fifteen
components declared, an edit still produced a reload that ran the old file. The `qmldir` in
`services/` is there because singletons require one, not for reload behaviour. Treat this as
upstream. After editing anything under `modules/common/`:

```sh
touch files/quickshell/default/shell.qml && sleep 3
```

If a measurement contradicts the source, re-take it after a forced reload before believing it.

### Reading the log

```sh
quickshell log -t 40        # last 40 lines
quickshell log -f           # follow
```

A delegate warning of the form `Cannot read property ... of null` comes from a `Repeater` row whose
model entry has already gone: the bindings re-evaluate for a frame after teardown. Harmless in
effect, but it is noise that hides real errors, so guard the dereference —
`row.thing?.prop ?? fallback` — rather than living with it. Note that `required property var
modelData` does **not** prevent this; it stops the row being *unset*, not *null* (DI-021).
