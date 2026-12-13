# Dynamic Island — Technical Debt and Refactoring Plan

Companion to [`DYNAMIC_ISLAND_ISSUES.md`](DYNAMIC_ISLAND_ISSUES.md) (evidence and issue IDs) and
[`DYNAMIC_ISLAND_AGENT_GUIDE.md`](DYNAMIC_ISLAND_AGENT_GUIDE.md) (how the system works today).

**Status: approved 2026-12-02; complete.**

| Phase | State |
|---|---|
| 0 — debug IPC + probe tooling | **done** (2026-12-02) |
| 1 — one surface at a time (R-A1) | **done** (2026-12-02) — DI-006/007/008 verified fixed |
| 1b — state out of `ActionsView` (R-E1) | **done** (2026-12-02) — DI-016 verified fixed |
| 2 — window height (R-C3) | **done** (2026-12-02) — DI-003/010 verified fixed |
| 3 — overlay layer, one tooltip (R-A2) | **done** (2026-12-02) — DI-001/009/012/013 verified fixed |
| 4 — state machine (R-B1) | **done, scoped down** (2026-12-02) — two axes made explicit; lifecycle rewrite declined, see §6 Q6 |
| 5 — panel/content split, pre-resolved targets (R-C1/R-C2) | **done** (2026-12-02) — DI-004/017 verified fixed |
| 6 — input mode, gestures (R-D1) | **done** (2026-12-02) — DI-005/011/018 fixed |
| 7 — animation vocabulary, guards (R-F1/R-F2) | **done** (2026-12-02) — DI-002/015/020 fixed |

**All seven reported issues are fixed.** One tracked item, DI-014, is deliberately left open; the
reasoning is in §6 Q6 and in its issue entry. Two fixes (DI-005, DI-018) have measured mechanisms
but a final gesture that could not be machine-verified here — listed under "worth a human check"
in the issue tracker's history.

**Phase 1b reordering (resolved).** The plan put R-E1 before R-A1 because R-A1 proposed unloading cold
surfaces. As implemented, phase 1 gates visibility only at the *surface* level (conveyor / media /
notification) and unloads nothing — `ActionsView` lives inside the conveyor, which stays realised
whenever it is the active surface. The state migration therefore is not yet a prerequisite; it
became one before phase 5, and it landed there.

---

## 1. What is actually wrong

The island works, and much of it is well made. The alert subsystem in particular is genuinely well
separated (`AlertService` owns a priority-ordered model; each alert owns its content and registers a
`Component`; `AlertStack` owns arrangement; `AlertCard` owns the shell) and needs almost no
architectural change.

The problems are concentrated in the **main island pill**, and they share a single shape: *the pill
is simultaneously the panel, the clip, the layout container, the input surface and the host of three
mutually exclusive content surfaces.* Because one object owns all of those roles, every fix for one
role damages another. The history visible in the code is a chain of exactly that:

- Tooltips needed to escape the pill → clipping was disabled for the status view → inactive view
  content became visible below the pill (DI-001).
- The hover catcher competed with pill controls → its handlers were disabled while open → scroll-to-
  cycle, media-card dismissal and pinned dismissal all died (DI-018), and the hover problem was not
  fixed because the real cause was elsewhere (DI-008).
- The surface must not resize mid-animation → heights were reserved up front → the reservation was
  then added twice, reintroducing the resize it was meant to prevent (DI-003) and pushing the window
  past the screen edge (DI-010).
- Views must not be crushed mid-slide → width became a step function of the conveyor → contraction
  takes twice as long as expansion (DI-004).

So the goal is not to add abstractions. It is to **split the roles the pill currently conflates**, so
that a change to one role cannot damage another.

### Debt inventory

| # | Debt | Evidence | Drives |
|---|---|---|---|
| T1 | Three mutually exclusive content surfaces permanently instantiated and stacked in one pill, hidden by opacity only | DI-008 | DI-006, DI-007, DI-009 |
| T2 | Tooltips rendered inside the clipped panel, forcing clipping off | DI-013, DI-012 | DI-001 |
| T3 | Panel geometry and content geometry are the same object | DI-013, DI-017 | DI-001, DI-010 |
| T4 | Size targets derived from animated or stepped values | DI-004, DI-020 | DI-002, DI-004 |
| T5 | Window height arithmetic double-counts the notification surface | DI-003, DI-010 | DI-003, DI-010 |
| T6 | No transition lifecycle: 6 `duration + 20` timers, 9 `Qt.callLater`, 4 `*Tick` counters | DI-014 | DI-002 |
| T7 | No animation vocabulary: 14 hard-coded durations, 24 animations with no easing | DI-002 | DI-002 |
| T8 | Hover competed for by stacked `MouseArea`s instead of observed by `HoverHandler`s | DI-009 | DI-007 |
| T9 | Input mode conflated into one `pinned` flag; gesture handlers disabled while open | DI-005, DI-011, DI-018 | DI-005 |
| T10 | View state split across two singletons as a derived string plus 5 independent booleans | §2.2 | DI-001, DI-002 |
| T11 | Container reaches into one specific view for its own geometry; no view contract | DI-017 | — |
| T12 | View-local session state that cannot survive view unloading | DI-016 | blocks R-A1 |
| T13 | Unguarded `itemAt()` dereferences in stack layout | DI-015 | — |

### 2.2 — the state model, concretely

`IslandService` carries **22 properties** and 4 timers; `IslandModule` adds 13 more properties and
3 timers. Within that, *what the pill shows* is encoded as:

- a derived string `IslandService.view` with a 5-level priority chain
  (`peeked` > `statusOpen` > `recordingView` > `heldOpen` > `views[viewIndex]`), and
- three **independent booleans** that override the pill's content entirely and are not part of that
  chain: `mediaExpanded`, `NotificationService.panelOpen`, `NotificationService.toastActive`.

So there are really two orthogonal axes — *which cycle view* and *which surface occupies the pill* —
represented as one string plus three booleans in two different singletons, with the overlay states
(`status`, `speech`, recording) smuggled into the string axis where they then need special cases in
`ViewSlot.distance` to stop them behaving like conveyor steps. Every one of DI-001's three
compounding mechanisms traces back to that smuggling.

---

## 2. Target architecture

Five changes, in dependency order. Each is justified individually in §3.

```
                       ┌──────────────────────────────────────────┐
                       │ IslandService   (open/visibility/idle)   │
                       │ IslandViewModel (surface + view axes)    │  <- R-B1
                       └──────────────────┬───────────────────────┘
                                          │  surface, view, transition state
   PanelWindow (island)                   v
   ├── InputRegion            mask = panel ∪ alert stack
   ├── IslandPanel            owns geometry + background + clip ONLY    <- R-C1
   │   └── SurfaceHost        exactly ONE surface realised at a time    <- R-A1
   │       ├── ConveyorSurface  (default | workspaces | applications | actions)
   │       ├── StatusSurface
   │       ├── SpeechSurface
   │       ├── MediaSurface
   │       └── NotificationSurface
   ├── OverlayLayer           tooltips + selection ring, ABOVE the clip <- R-A2
   └── AlertStack             unchanged
```

Key invariants the target architecture guarantees:

1. **One surface is realised at a time.** Inactive surfaces are not in the scene, so they cannot
   intercept input or contribute geometry. (Kills DI-006, DI-007, DI-008.)
2. **The panel clips unconditionally.** Nothing that must escape the panel lives inside it.
   (Kills DI-001, DI-013.)
3. **Size targets are known before the transition starts**, never derived from an animated value.
   (Kills DI-004, and DI-002's direction asymmetry.)
4. **The window surface never resizes during a transition.** One height expression, no
   double-counting, clamped to the screen. (Kills DI-003, DI-010.)
5. **Hover is observed, never competed for.** (Kills DI-009.)

---

## 3. Proposed changes

Each change states: the problem, why the current form is wrong, the change, affected files,
benefits, regressions/trade-offs, and how it will be tested.

Classification: **Essential** (fixes a reported issue; no reasonable alternative) ·
**Recommended** (prevents the issue class from recurring) · **Optional** (quality only).

---

### R-A1 — Realise exactly one pill surface at a time · **Essential** · ✅ **DONE (phase 1)**

> **As implemented.** Each surface (`slotLayer`, `mediaView`, `notificationView`) declares a
> readonly `active` property and binds `visible: active || opacity > 0.001`. `active` keeps the
> surface in the scene for the whole of a fade-in; the opacity term keeps it there for the rest of a
> fade-out and drops it once genuinely invisible. `enabled` is kept as the semantic gate but is no
> longer relied on for input isolation. `notificationView` has no single opacity of its own (its
> panel and toast children each fade), so it watches `notificationOpen || notificationSurfaceHeight > 0`
> — the held reserved height already covers the close morph.
>
> Neither mitigation from the proposal below was needed: no surface had to be unloaded, and the
> rebuild hitch did not materialise (measured — see DI-008). The simpler change was sufficient.
>
> Verified by `scripts/island-probe.js surfaces` (invariant), `hover status` (nine meters) and
> `hover` (default view). DI-006, DI-007, DI-008 closed.

**Problem.** DI-008, DI-006, DI-007. `MediaView` and `NotificationView` are permanently
instantiated, `anchors.fill: parent` siblings of the view conveyor, hidden with `opacity: 0` +
`enabled: false`. Their descendant `MouseArea`s remain effectively enabled (measured) and own
pointer input over the pill's right half in **every** view, including the default one.

**Why the current form is wrong.** It relies on `enabled: false` propagating down a subtree to
remove it from the input path. Qt's effective-enable propagation early-returns when a subtree
already matches the new state, so with the per-button `enabled` bindings
(`MediaService.canGoPrevious`/`canToggle`/`canGoNext`) flipping independently of the parent's, inner
items can be left enabled. This is not a tunable detail — **an item that is not meant to be
interactive must not be in the scene**. Opacity-hiding is a rendering decision being used as an
input decision.

The existing comments defend opacity-hiding on performance grounds: toggling `visible` "tears down
and rebuilds this item's whole scene graph … landing a one-time hitch right at the start of the grow
animation" (`NotificationView.qml:56-61`). That concern is real and must be respected — which is why
the proposal is not simply "set `visible: false`".

**The change.** Introduce `SurfaceHost`, a `Loader`-based (or `StackLayout`-like) host that realises
one surface at a time, with two mitigations for the rebuild cost:

1. **Keep-warm for the surfaces where the hitch is measurable.** The panel and toast stack may stay
   loaded but must be moved *out of the input and layout path* when inactive — parented into an
   inert holder with `visible: false`. `visible: false` was measured to fully remove the
   interception; the rebuild cost it was avoiding applies to *destroying* the item, not to hiding a
   loaded one. If hiding alone still costs a frame, an `opacity: 0` + `visible: false` combination
   can be entered one frame *before* the morph begins, driven by the transition lifecycle (R-B1), so
   the cost lands before any motion rather than during it.
2. **Unload genuinely cold surfaces** (`speech`, recording submenus) through `Loader.active`.

Either way the invariant is absolute: **at most one surface is `visible` and in the input path.**

**Affected files.** `modules/island/IslandModule.qml` (surface declarations, `slotLayer`),
new `modules/island/SurfaceHost.qml`; `modules/island/views/MediaView.qml`,
`modules/notifications/NotificationView.qml` (no longer self-hide); `modules/island/views/*`.
Blocked by **R-E1** (DI-016) for any surface whose state must survive.

**Expected benefits.** Closes DI-006, DI-007, DI-008 and the suspected mis-click in DI-008-Q1.
Removes an entire class of future bug: a hidden surface can no longer affect a visible one.
Also removes `mediaView.implicitHeight` from the window-height expression as a live dependency.

**Regressions / trade-offs.** (a) The rebuild hitch the current code avoids may return if mitigation
1 is insufficient — must be measured, not assumed. (b) `activeViewRoot()` and the keyboard-ring walk
must follow the realised surface rather than switching on a view name. (c) `maxPillHeight` currently
reads `mediaView.implicitHeight` from an always-instantiated item; with lazy surfaces that size must
come from a constant or from the view model, not from a possibly-unrealised item.

**How it will be tested.** The DI-006 nine-gauge fresh-entry sweep (all nine must hover, at centre
and ±18px); the DI-007 default-view sweep (owner of hover must equal the control geometrically
present at every x, for all four cycle views); a frame-timing check on panel open/close to confirm no
new hitch; manual click check on the right-hand indicators with a player running.

---

### R-A2 — Move tooltips and the selection ring into an overlay layer above the clip · **Essential** · ✅ **DONE (phase 3)**

> **As implemented.** Three pieces:
>
> - `services/TooltipService.qml` — a singleton holding the one active request. There is one
>   cursor, so at most one tooltip can be wanted; a single shared request replaced per-instance
>   bubbles entirely. `request()`/`release()` are guarded against a null source, and `release()`
>   only clears if the caller still owns the request (so a control losing hover after its neighbour
>   claimed the tooltip cannot cancel the neighbour's bubble).
> - `modules/common/Tooltip.qml` — zero-sized, no `MouseArea`, one `HoverHandler` attached to the
>   **host** in `Component.onCompleted`. Gained `content` (rich tooltips), `hideDelay` (the 200ms
>   grace `MetricGauge` had earned against Qt's hover revalidation, now shared) and `active`.
> - `modules/island/OverlayLayer.qml` — a sibling of the panel at `z: 5` rendering the single
>   bubble, with `enabled: false` so it can never intercept input.
>
> `pill.clip` is unconditionally `true` and the `z` flip is gone. `MetricGauge`'s inline bubble
> was deleted in favour of a `content` component.
>
> **The selection ring was left inside the pill.** It is a border drawn around a control that rides
> the conveyor, so it *should* be clipped with its target; moving it to the overlay would have it
> escape the panel, which is wrong. The proposal's mention of it was mistaken.
>
> **Three handler-attachment strategies were measured** (recorded in `Tooltip.qml`): a host-sized
> Tooltip item with a local handler fires but still blocks the host; a declarative
> `parent: root.host` binding never fires because `root.parent` is unset at construction; the
> imperative assignment works. Do not "simplify" it back to a binding.
>
> Verified: clip `true` on every frame entering status; the control (not its Tooltip) owns hover at
> every position in the default view; tooltips fire in all four cycle views and on all nine meters;
> the rich bubble renders at `139x90 @(67,74)`, below the panel's clipped bounds. DI-001, DI-009,
> DI-012, DI-013 closed.

**Problem.** DI-001, DI-012, DI-013, DI-009. Tooltips live inside the clipped pill, so `clip` is
switched off whenever the status view is active; and there are two unrelated tooltip
implementations, one of which steals hover from its host.

**Why the current form is wrong.** It makes containment and annotation mutually exclusive. A panel
cannot both clip its content and let a child draw outside itself — so one of the two has to be given
up, and the code gives up containment for one specific view, which is exactly when the leak appears.
`pill.z` is flipped for the same reason. The shared `Tooltip` already solves escaping correctly, by
reparenting its bubble to `window.contentItem` — but it reparents *on show*, which is a mutation of
the scene graph during interaction, and it fills its host with a hover-blocking `MouseArea`.

**The change.** Three parts:

1. **One tooltip mechanism.** Keep `modules/common/Tooltip.qml` as the only implementation; delete
   `MetricGauge`'s inline `tip` and express the meter bubble through the shared component (it needs
   rich content — title + key/value rows — so `Tooltip` gains an optional `contentComponent`
   alongside `text`).
2. **A declared overlay layer.** `OverlayLayer` is a sibling of the panel, above it, never clipped.
   Tooltips register their bubble with it (an attached-property or a small singleton registry) and
   it owns positioning and on-screen clamping. No reparenting at show time; the bubble is created in
   the overlay from the start.
3. **Hover observed, not consumed.** `Tooltip` replaces its full-size `MouseArea` with a
   `HoverHandler`, which does not block hover for items beneath it (verified by the accidental
   experiment recorded in DI-006: a window-filling item with a `HoverHandler` *did* block hover
   because the handler sets `acceptHoverEvents` on its parent `Item` — so the handler must be
   attached to the **host** control via `parent`, not to a new full-size `Item` of its own).
   This point needs a confirming measurement during implementation.

With tooltips out of the panel, `pill.clip` becomes unconditionally `true` and the `z` flip goes
away.

**Affected files.** `modules/common/Tooltip.qml`, `modules/common/MetricGauge.qml`,
new `modules/island/OverlayLayer.qml`, `modules/island/IslandModule.qml` (clip, z, selectionRing),
all 12 `Tooltip` call sites (no API change intended for the plain-text case).

**Expected benefits.** Closes DI-001, DI-009, DI-012, DI-013. The panel clips unconditionally, so no
future view can leak. Host controls regain hover feedback and the pointing-hand cursor. One tooltip
behaviour everywhere (one delay, one fade, one placement rule).

**Regressions / trade-offs.** (a) Tooltip placement becomes an overlay-coordinate calculation; a
bubble anchored to a control that is sliding on the conveyor must either follow it or suppress
itself during transitions — needs an explicit decision (see §6, Q4). (b) The status pill currently
reserves `statusTooltipRoom: 120` in the window height for its bubbles; the overlay still lives
inside the same `PanelWindow`, so that reservation stays — unless tooltips move to their own
`PanelWindow`, which is heavier and is **not** proposed. (c) Restoring hover to host controls will
make hover tints appear in places they currently never did; that is a correctness fix but it is a
visible change.

---

### R-B1 — An explicit island state machine with a transition lifecycle · **Essential** · ⚠️ **PARTIALLY DONE (phase 4) — see below**

> **What was done.** The two axes are now explicit, inside `ViewSlot`:
> `cycleMember` (is this slot part of the scroll cycle?), `overlayActive` (does an overlay own the
> panel?) and `shown` (should it be on screen?). `distance` is now only ever a conveyor *position*,
> and overlays stay at 0 and cross-fade. Previously `distance` returned a position of `2` to mean
> "not shown", which snapped the outgoing view 128px down while its opacity eased out over 250ms —
> position and opacity disagreeing, which made overlay swaps pop and was mechanism 2+3 of DI-001.
>
> **What was declined, and why.** The `IslandViewModel` singleton and the `transitionStarted` /
> `transitionFinished` lifecycle were **not** built. The six `duration + 20` timers remain. Full
> reasoning in DI-014 and §6 Q6; in short: the timers are robust *because* they are unconditional,
> the convergence-watching replacement adds a failure mode they do not have, and every reported
> symptom that traced partly to the missing lifecycle was fixed directly instead (by making the
> panel clip, and by resolving size targets before the transition).
>
> This is the one place the plan was not followed as written. It is recorded as a decision rather
> than quietly dropped.

**Problem.** DI-001, DI-002, DI-014, T10. What the pill shows is one derived string with a 5-level
priority chain plus three independent booleans in two singletons. There is no "transition
started/finished" event, so six timers guess it from `Config.animationDuration + 20`, nine
`Qt.callLater` calls paper over binding order, and overlay views are smuggled into the conveyor's
string axis where they need special cases to stop behaving like conveyor steps.

**Why the current form is wrong.** Two orthogonal facts are stored in one field, so they cannot be
reasoned about independently, and the transitions between them are implicit. Interrupting a
transition is only survivable because individual timers carry hand-written guards. Every issue in
cause group C traces back to the absence of an explicit transition.

**The change.** Introduce `IslandViewModel` (a singleton, or a non-visual component owned by
`IslandModule`) exposing two explicit axes and a transition state:

```qml
// WHICH surface occupies the panel — exactly one, resolved by priority, with
// the priority written once in one place instead of spread over four files.
enum Surface { Conveyor, Status, Speech, Media, NotificationToast, NotificationPanel }
readonly property int surface

// WHICH cycle view the conveyor shows. Meaningful only when surface == Conveyor.
readonly property string conveyorView
readonly property int    conveyorIndex   // unwrapped accumulator, as today

// Transition lifecycle — the thing that does not exist today.
readonly property bool transitioning
readonly property int  transitionKind    // SurfaceSwap | ConveyorStep | OpenClose | Resize
signal transitionStarted(int kind)
signal transitionFinished(int kind)
```

`transitionFinished` is driven by the actual animation (`onRunningChanged` of the driving animation,
or a single `ParallelAnimation`'s completion) — **not** by a duration timer. The six
`duration + 20` timers become listeners on it. `IslandService` keeps what it is genuinely good at:
visibility, idle/peek countdowns, pin state, and the IPC surface.

**Affected files.** New `services/IslandViewModel.qml` (+ `services/qmldir`);
`services/IslandService.qml` (sheds view-resolution to the view model);
`modules/island/IslandModule.qml` (reads two axes instead of parsing a string; `pillClose`,
`mediaCollapse` become lifecycle listeners); `modules/island/IslandDim.qml` (`hideTimer`);
`modules/notifications/NotificationView.qml` (`heightHold`);
`modules/alerts/AlertCard.qml` (`removeTimer` — may keep its own timer, it is card-local);
`modules/island/views/ActionsView.qml` (recording view registration).

**Expected benefits.** Closes DI-014; required groundwork for R-C2 (which needs the incoming
surface's size *before* the transition) and R-A1 (which needs to know when it is safe to unload).
Removes the `ViewSlot.distance` special cases for status/speech/recording, which is one of DI-001's
three mechanisms. Makes interrupted and rapidly-triggered transitions a defined case rather than an
emergent one.

**Regressions / trade-offs.** This is the largest change and touches the most files. The priority
chain must be transcribed exactly or view precedence changes subtly (e.g. a notification peek
arriving while a recording is running). Mitigation: transcribe the chain as a single function with a
table of the current behaviour, and keep `IslandService.view` as a deprecated read-only alias during
migration so the IPC contract (`activeView()`) does not change.

---

### R-C1 — Separate panel geometry from content geometry · **Essential** · ✅ **DONE (phase 5)**

> **As implemented.** Rather than a new `IslandPanel.qml`, the contract went onto `ViewSlot`:
> `contentHeight`, `horizontalPadding` and `verticalPadding`, with defaults suiting the compact
> views. The panel reads `activeSlotWidth` / `activeSlotHeight` / `activeSlotPadding` — a
> `Math.max` over every slot's `active ? value : 0`, which picks out the one active slot — and no
> longer mentions any view by name. The status view's taller row and tighter padding are declared
> at its own slot.
>
> Extracting the panel into its own file was *not* done: once the geometry stopped reaching into a
> specific view, the remaining coupling was gone and a new file would have been movement without
> benefit. All seven view widths were recorded before and asserted unchanged after: default 188,
> workspaces 284, applications 204, actions 402, status 414, speech 224, media 400.

**Problem.** DI-001, DI-013, DI-017, T3. The pill is the panel, the clip, the layout container and
the content host at once, so `IslandModule` reaches into one specific view for its own metrics
(`statusView.implicitHeight`, `statusView.verticalPadding`, `statusView.horizontalPadding` at
`IslandModule.qml:20-24`) and there is no contract for what a view must provide.

**The change.** `IslandPanel` owns only: position, size, radius, background (the existing
three-piece cap/fill/cap decomposition, which is sound and should be preserved verbatim), border,
shadow and `clip: true`. It knows nothing about any view. Content sizing comes from a declared
contract the view model resolves:

```qml
// Every surface declares its own metrics. The panel asks; it never reaches in.
readonly property real contentWidth      // required
readonly property real contentHeight     // required
readonly property real horizontalPadding // optional, defaults to Config island padding
readonly property real verticalPadding   // optional
```

The status view's padding stops being a special case in the container and becomes one surface's
answer to a question every surface answers.

**Affected files.** New `modules/island/IslandPanel.qml`; `modules/island/IslandModule.qml`;
all of `modules/island/views/*` (each declares its metrics); `config/Config.qml` (default padding
tokens).

**Expected benefits.** Closes DI-017 and the container half of DI-013. Adding a view stops requiring
edits to `IslandModule`'s geometry expressions. Unconditional clipping becomes possible (with R-A2).

**Regressions / trade-offs.** Every view file is touched, so a transcription error changes a
specific view's size. Mitigation: record each view's current settled `implicitWidth` first
(measured today: default 188, workspaces 284, applications 204, actions 402, status 414, speech 224,
media 400) and assert them unchanged afterwards.

---

### R-C2 — Resolve size targets before the transition, not during it · **Essential** · ✅ **DONE (phase 5)**

> **As implemented.** `ViewSlot.visibleWidth` (a step function of the animated conveyor) became
> `targetWidth` (`active ? implicitWidth : 0`). The panel's width target is therefore correct the
> instant `IslandService.view` changes, and one `Behavior` carries it. Mid-slide the outgoing view
> keeps its own width and is clipped by the shrinking panel — decision Q2, and only safe because
> phase 3 made the clip unconditional.
>
> Measured symmetric: contraction 414→340→246→208→200, expansion 200→233→275→290→296, both moving
> from the first sampled frame. `MetricGauge` also moved its `Behavior`s off the implicit size
> (DI-020).

**Problem.** DI-004 (measured: contraction 500ms with the first 250ms motionless vs. expansion
250ms), DI-002(a), DI-020.

**Why the current form is wrong.** `pill.width` is the max over slots of
`Math.abs(distance) < 1 ? implicitWidth : 0` — a **step function of an animated value**. The outgoing
view's full width counts until the conveyor animation ends, so the width target only becomes correct
at the moment the slide finishes, and `Behavior on width` then runs a second, fresh animation. The
intent was sound ("a wide view is never crushed mid-slide") but tying the target to the animated
position makes the target arrive late by exactly one animation duration.

**The change.** The panel's size target is a function of the **incoming** surface, resolved when the
transition is *declared* (R-B1's `transitionStarted`), and both position and size are driven from a
single parameter:

- The target is `incomingSurface.contentWidth + padding * 2`, known immediately in both directions.
- Content is protected from being crushed mid-slide not by inflating the panel, but by letting the
  outgoing content keep its own width while it translates out — the clip (now unconditional, R-A2)
  hides the overflow. This is what clipping is *for*, and it is only possible once clipping is
  reliable.
- One `Behavior` (or one `ParallelAnimation` owned by the transition) drives width, height and
  conveyor offset together, so they cannot disagree.
- `MetricGauge` animates its explicit size and leaves `implicitWidth`/`implicitHeight` as stable
  layout inputs (DI-020), and its `SmoothedAnimation`s become ordinary `NumberAnimation`s with the
  shared tokens (their stated `duration`/`easing` are currently ignored).

**Affected files.** `modules/island/IslandModule.qml` (`pill.width`/`height`, `ViewSlot`),
new `modules/island/IslandPanel.qml`, `modules/common/MetricGauge.qml`. Depends on R-B1, R-C1, R-A2.

**Expected benefits.** Closes DI-004 and DI-002(a). Expansion and contraction become the same
operation in opposite directions. Removes the only remaining use of an animated value as a layout
input.

**Regressions / trade-offs.** Outgoing content will be clipped during a slide where it previously
stayed fully visible inside an inflated panel. That is the intended behaviour change, but it *is* a
visible difference and needs the user's eye: a wide view leaving a narrow one will now be cut off by
the shrinking panel rather than keeping the panel wide until it is gone. If that reads badly, the
fallback is to keep the panel at `max(outgoing, incoming)` for the **first half** of the transition
and ease to the incoming width over the second half — still symmetric, still one animation, but
preserving more of the current look. **Needs a decision (§6, Q2).**

---

### R-C3 — One correct window-height expression, clamped to the screen · **Essential** · ✅ **DONE (phase 2)**

> **As implemented.** `alertShift` is gone. Two new properties carry the intent:
> `panelReservedHeight = max(reservedPillHeight, notificationSurfaceHeight)` and
> `alertStackTop = outerGap + panelReservedHeight + alertGap`. The window height and the alert
> stack`s own `y` both measure from `alertStackTop`, so they can no longer disagree, and
> `implicitHeight` is wrapped in `Math.min(screenHeight, ...)` as a guard.
>
> (**Updated in R-G1:** this generalised to `stacksTop`, from which both `toastStackTop` and
> `alertStackTop` now derive, since the toast stack joined the alert region. The invariant is
> unchanged — one binding, measured from by both the window and the stacks.)
>
> `alertStackTop` is algebraically identical to the old stack position
> (`outerGap + reservedPillHeight + alertGap + max(0, notifH - reservedPillHeight)`), so alert
> placement is unchanged — verified at 440 with the panel open, matching the old value.
>
> Verified: window height constant at 548 across panel open/close and toast show/hide
> (`island-probe.js notify` reports "OK: window height constant at 548"). DI-003, DI-010 closed.

**Problem.** DI-003 (measured surface resize 548 ↔ 864 at the start/end of every panel transition)
and DI-010 (measured 864px surface on a 768px screen).

**Why the current form is wrong.** Pure arithmetic: the second term of the `Math.max` adds
`alertShift` (= `notificationSurfaceHeight - reservedPillHeight`) on top of `maxPillHeight`, which
already contains the full notification panel height. The notification surface is counted twice, for
a 384px overshoot that both resizes the surface and overflows the screen. The *strategy* documented
in the comments (reserve the worst case once so the surface never resizes) is correct and should be
kept; only the expression is wrong.

**The change.**

```qml
// The alert stack hangs below whatever the panel currently reserves, so the
// shift is relative to the reserved pill height -- not to the global maximum,
// which already includes the notification surface.
readonly property real alertStackTop:
    Config.outerGap + Math.max(reservedPillHeight, notificationSurfaceHeight) + alertGap

implicitHeight: Math.min(screenHeight, Math.max(
    Config.outerGap + maxPillHeight + reservedRoom,
    alertStackTop + alertStack.targetContentHeight + shadowRoom))
```

With today's values: panel open → 8 + max(36, 420) + 12 = 440, + 0 + 40 = 480 < 548, so the window
stays 548 and **does not resize at all**. Long toast → 192. Both measured cases become constant.
Plus an explicit screen clamp so the surface can never exceed the display.

Secondary: `NotificationView.targetHeight` is content-driven and can still settle a frame late
(async `AppTile` icons, wrapped `Text`). With the resize gone this no longer resizes the surface, but
the *pill* can still re-target mid-morph; fold the measurement into R-C2's "resolve before the
transition" rule by measuring the incoming toast stack before declaring the transition.

**Affected files.** `modules/island/IslandModule.qml` (`implicitHeight`, `alertShift`,
`AlertStack.y`), `modules/notifications/NotificationView.qml`.

**Expected benefits.** Closes DI-003 and DI-010. Removes 316px of permanently wasted surface in the
common case and makes the "reserve once" strategy actually hold.

**Regressions / trade-offs.** Low risk; it is a narrowing of an over-large value. The alert stack's
`y` must be derived from the *same* `alertStackTop` expression or alerts will overlap the panel —
they are currently two separate expressions that happen to agree. Deriving both from one binding is
part of the change.

---

### R-D1 — A single explicit input mode, and gestures that work while open · **Essential** · ✅ **DONE (phase 6, revised — see DI-025)**

> **Revised 2026-12-02.** The two-mode implementation described below was built on a false premise
> and has been replaced. `OnDemand` grants the keyboard *and* the pointer together after one click
> (measured with an injected click — DI-025), so the modes, Super+Tab and the Tab handler were
> working around a constraint that does not exist. They are deleted. The model is now "focus
> follows the gesture you opened it with", and the dim is driven by *observed* focus
> (`keyHandler.activeFocus`) so it can never claim the keyboard it does not hold.

> **As implemented.** `IslandService.keyboardMode` is separate from `pinned`. Pinned =
> pointer-live (`WlrKeyboardFocus.None`), dim, backdrop dismisses. Keyboard mode = `Exclusive`,
> entered by the new Super+Tab keybind (`island keyboardMode`) and left with Tab, which the island
> can hear because it holds focus. `criticalOpen` is excluded from keyboard mode as before, so the
> automatic pin stays silent — it fell out of the model rather than needing a special case.
>
> Option (c) from the question below, as chosen. The entry keybind is the fallback mechanism: the
> `OnDemand`-plus-click experiment that might have removed the need for modes entirely was never
> run, and is still worth trying (see §6 Q1 follow-up).
>
> The gestures became one unguarded `MouseArea` — not a `TapHandler`, because a `MouseArea` only
> gets a press nothing above it claimed, which is exactly "empty space"; a `TapHandler`'s passive
> grab would have fired alongside the control under the cursor.

**Problem.** DI-005, DI-011, DI-018. Two independent faults block pinned dismissal, and three
pointer interactions are dead whenever the island is open.

**Part 1 — re-enable the island's own gestures (no decision needed).** All three handlers on
`hoverCatcher` are guarded `enabled: !island.pillOpen`, and `pillOpen` is true for the island's whole
visible life, so scroll-to-cycle (the *only* `onWheel` handler in the shell), empty-space media
collapse and pinned empty-space dismissal are all unreachable. The guard was added to stop the
catcher competing with pill controls for hover — a problem that R-A1 removes at its source, and
which is in any case the wrong tool: a `HoverHandler` on the catcher does not need to compete,
because hover should be *observed* (R-A2/T8).

The change: split the catcher's two roles. An **input region provider** (geometry only, feeding
`mask`) and a **gesture surface** that is active whenever the island is open, sitting *below* the
content, carrying the wheel handler and the empty-space tap. Content above it claims its own events
first; anything that reaches the gesture surface is by definition empty space.

**Part 2 — what pinning means (decision required).** Measured: `WlrKeyboardFocus.Exclusive` gives
keyboard but kills *all* pointer input to the island and the dim; `OnDemand` and `None` give pointer
but no keyboard, because `OnDemand` grants focus on click and the island is pinned by a keybind.
They are mutually exclusive under one flag. Options:

- **(a) Pointer-first.** `OnDemand`. The mouse works fully; the keyboard ring arrives after the user
  clicks the island once. Backdrop dismissal works. Cost: Super+I no longer gives immediate keyboard
  navigation — a regression for a deliberate feature.
- **(b) Keyboard-first, dismissal moved inward.** Keep `Exclusive`, accept that a pinned island is
  mouse-only-via-keyboard, and make dismissal reliable without the pointer: Escape already works
  (`handleKey` → `back()` → `hide()`); make that the documented contract and stop pretending the
  backdrop is clickable (it cannot receive the click). Cost: DI-005 is closed by *removing* the
  feature, not fixing it. Honest, but it is a behaviour change the user must choose.
- **(c) Two distinct modes.** Separate "pinned" (stays open, dim, pointer fully live, `OnDemand`)
  from "keyboard mode" (`Exclusive`, entered explicitly — e.g. the first arrow-key press, or a
  second Super+I). Pointer and keyboard each work in the mode that is about them, and the mode is
  visible to the user through the selection ring. Cost: one more state and a mode indicator; the
  transition rule needs care (an arrow key arriving while unfocused cannot be observed, so entry has
  to be driven by the keybind, not by key input).
- **(d) Escalate upstream.** The pointer consequence of `Exclusive` is not documented by Quickshell
  and may be a Hyprland bug worth reporting. Not a fix on its own; worth doing alongside (a) or (c).

**Recommendation: (c)**, with (a)'s behaviour as the default mode. It is the only option that keeps
both features; the extra state is small and genuinely reflects two different user intents, and it
makes the existing `criticalOpen` exclusion (which already wants "pinned but no keyboard, no dim")
a natural case of the same model rather than a special case.

**Affected files.** `modules/island/IslandModule.qml` (`keyboardFocus`, `hoverCatcher` split),
`modules/island/IslandDim.qml`, `services/IslandService.qml` (`pinned` → mode),
`files/hyprland/hyprland.lua` only if a second keybind is wanted.

**Expected benefits.** Closes DI-005, DI-011, DI-018. Restores scroll-to-cycle, which is the
island's documented primary navigation.

**Regressions / trade-offs.** Depends on the option chosen; stated per option above. Re-enabling the
gesture surface risks re-introducing hover competition if R-A1/R-A2 are not landed first — hence the
ordering in §4.

**How it will be tested.** Pinned: hover an island control (must report hover), press arrow keys
(selection must move in keyboard mode), click the backdrop (must dismiss). Open: scroll (must
cycle), scroll in a submenu (must back out one level), click empty card space (must collapse).

---

### R-E1 — Move view-local session state into services · **Recommended** · ✅ **DONE (phase 1b)**

> **As implemented.** A new `RecorderService` for the capture session, and the power profile into
> `TogglesService` (which already held exactly this kind of state, after an earlier migration out
> of the same view — its header says so). `RecorderService` also owns the rule that a running
> recording defaults the island to that recording's view, so the island's view follows the session
> rather than a view mutating island state from a signal handler. `ActionsView` keeps readonly
> aliases, so the remaining 600 lines read unchanged. Both services expose IPC.
>
> `CaptureService` was deliberately *not* reused: it answers "what is capturing right now" off the
> pipewire graph, which is a different question from "what has the island started".

**Problem.** DI-016. `ActionsView` owns `powerProfile`, `recording` and `videoMode`, with comments
acknowledging they belong in services. It survives only because views are never destroyed — so it
**must** be fixed before R-A1 makes surfaces unloadable, or a running recording loses its state when
the view unloads.

**The change.** Move capture state to a `CaptureService` (a `CaptureService.qml` already exists —
confirm whether it is the right home) and power-profile state to `PowerProfileService` or
`TogglesService`. `ActionsView` becomes a renderer, as `WorkspacesView` already is
("*Workspace data lives in WorkspacesService; this view only renders it*" — the pattern to follow).

**Affected files.** `modules/island/views/ActionsView.qml`, `services/CaptureService.qml`,
`services/TogglesService.qml` or a new `services/PowerProfileService.qml`, `services/qmldir`.

**Benefits.** Unblocks R-A1. Removes a view driving global island state from a property handler.

**Trade-offs.** `ActionsView` is the largest view (698 lines); this touches it substantially while
R-C1 also touches it. Sequence them in one pass over the file rather than two.

---

### R-F1 — An animation vocabulary · **Recommended** · ✅ **DONE (phase 7)**

> **As implemented.** Eight tokens in `Config`, named for what the motion means:
> `durationReactive` 80, `durationInstant` 120, `durationQuick` 150, `durationSmooth` 200,
> `durationStandard` 250, `durationReveal` 600, `durationPulse` 600, `durationAmbient` 7000, plus
> `easingStandard` and `easingPulse`. `animationDuration` is retained as an alias for
> `durationStandard`, since 21 call sites are written against it and it reads correctly at them.
>
> `durationReveal` and `durationPulse` are both 600 on purpose: they mean different things and may
> diverge later.
>
> 25 files rewritten. The inventory now returns only tokens, and **no animation is left without an
> easing** (24 were silently `Linear`). Four timings changed deliberately — 140→120, 160→150,
> 180→200, 300→250 — plus the three looping pulses unified at 600.

**Problem.** DI-002(b): 14 distinct hard-coded durations, 24 animations with no easing, the same
semantic motion timed differently in different files, and two `SmoothedAnimation`s whose stated
timings are inert.

**The change.** Name the motions in `Config.qml` and use the names everywhere:

```qml
// Durations, by what the motion means -- not by how long it happens to be.
readonly property int durationInstant:  120   // press feedback
readonly property int durationQuick:    150   // hover tints, small state changes
readonly property int durationStandard: 250   // panel morphs, view transitions (today's animationDuration)
readonly property int durationReveal:   600   // gauge/ring sweeps on reveal
readonly property int durationAmbient:  7000  // artwork spin

readonly property int easingStandard: Easing.OutCubic   // everything, unless there is a reason
readonly property int easingAmbient:  Easing.InOutSine  // looping ambient motion
```

Plus a documented rule: **every** animation names a duration token and an easing token; no literals,
no implicit `Linear`. `Config.animationDuration` stays as a deprecated alias for `durationStandard`
during migration.

**Affected files.** `config/Config.qml` and every file in the inventory (24 files).

**Benefits.** Closes DI-002(b). Makes "does this feel consistent?" a checkable property rather than
a judgement call: the inventory command in DI-002 should return only token names.

**Trade-offs.** Wide but shallow; a mechanical change with a real chance of a typo changing one
animation. Mitigation: land it as its own commit, touching nothing else, and diff the inventory
before/after. Some motions will deliberately change timing (the 140ms press in `MediaView` becomes
120ms) — small, intended, and the point of the change.

---

### R-F2 — Guard the alert stack's layout reads · **Optional** · ✅ **DONE (phase 7)**

**Problem.** DI-015. `contentWidth`, `contentHeight`, `targetContentHeight` and `yFor()` dereference
`repeater.itemAt(i)` without null checks; `itemAt()` returns null for a delegate that is not yet
created or is being destroyed, which would throw mid-binding and leave a stale stack height.

**The change.** Guard each read (`const it = repeater.itemAt(i); if (!it) continue;`). Optionally
replace the four hand-rolled reductions plus the `layoutTick` counter with a `Column`-based
arrangement, letting Qt do the layout — but the current form deliberately animates each card's own
height and lets the stack fall out of it, which a `Column` also supports. Worth considering, not
worth forcing.

**Affected files.** `modules/alerts/AlertStack.qml`.

**Trade-offs.** None for the guards. The `Column` variant risks changing the stack's motion, which
currently works well; treat separately and only if it simplifies genuinely.

---

### R-F3 — A permanent, documented debug IPC · **Recommended** · ✅ **DONE (phase 0)**

> **As implemented.** `modules/island/IslandDebug.qml` exposes the `islandDebug` target with
> `geom()`, `surfaces()`, `scene(x, y)` and `bounds(name)`. It is a `Scope`, not an `Item`,
> deliberately: an item layered over the island's content intercepts pointer events even when it
> looks inert, which is the exact bug class it exists to diagnose — a full-window `HoverHandler`
> probe did precisely that during the investigation and briefly made the whole island hover-dead.
>
> `IslandModule` binds `state` and `surfaceState` to object literals, so the knowledge of what is
> worth reporting stays with the component that owns it. `scene()` reports a unified `hover` field
> (`containsMouse`, else `hovered`, else `tooltipOpen`) because `HoverHandler` is not an `Item` and
> never appears in a scene walk — only the host item's published state is observable.
>
> `scripts/island-probe.js` wraps it with the sweep recipes, and its `surfaces` command asserts the
> one-visible-surface invariant on `visible` alone (not `enabled`, for the DI-008 reason).

**Problem.** Every measurement in `DYNAMIC_ISLAND_ISSUES.md` required temporary probes that were
then deleted. The next investigation starts from zero, and this is the second time (the former
`STATUS_HOVER_DEBUG.md` was the first) that a wrong conclusion was reached partly for lack of
instrumentation.

**The change.** A small permanent `IpcHandler` target (`islandDebug`) exposing read-only
introspection: `geom()` (window/panel/surface geometry and transition state), `scene(x, y)` (the
item stack at a point with `visible`/effective `enabled`/`opacity`/`z`/`clip`/hover state), and
`surfaces()` (which surfaces are realised). Document it in the agent guide along with the
cursor-warp recipe and the fresh-entry caveat.

**Affected files.** New `modules/island/IslandDebug.qml`, `modules/island/IslandModule.qml`,
`DYNAMIC_ISLAND_AGENT_GUIDE.md`.

**Benefits.** Makes the verification steps in this plan runnable rather than re-derivable. The probe
scripts used for this investigation can be committed alongside it.

**Trade-offs.** A permanent surface that must stay in step with the architecture. It is read-only and
small; the cost of it drifting is lower than the cost of having no instrumentation. If the island's
own `IpcHandler` is preferred over a new target, that is fine — the point is permanence, not naming.

---

### R-G1 — The notification toast stack is an alert surface, not an island view · **Essential** · ✅ **DONE (post-phase-7)**

> **As implemented.** `NotificationToast` moved out of the pill and became a sibling of it,
> positioned in the alert region. `island.notificationOpen` is now `NotificationService.panelOpen`
> alone; `island.floatingToasts`, `island.notificationWidth` and
> `island.notificationSurfaceTargetHeight` are gone. `syncVisibility()` reports only the centre, so
> a toast never sets `forceVisible`, and `closeSurfaces()` no longer clears the toast list.
> Verified: `node scripts/island-probe.js notify` asserts the island's view, pill geometry and
> window height are all unchanged by an arriving notification. See DI-041.

**Problem.** The pill had two notification surfaces, and only one of them was a surface. The
notification centre genuinely is the pill morphed — it is big, it is modal-ish, you navigate it. A
toast is not: it arrives unbidden, is read at a glance, and leaves. Treating both as
"`notificationOpen`" meant every arriving notification seized the island: it opened, dropped the
current view, resized to a reading width, suppressed its own idle countdown, and discarded the
toast list if the user closed it.

**Why the current form is wrong.** The island already had the right concept for this — the
alert/OSD stack — and the toasts were the only notification-shaped thing not using it. The cost was
not just the hijack. It forced a chain of workarounds that each looked local and sensible:

- the pill needed a second width and a second height branch for a content size it did not own;
- the pill's chrome needed hiding (DI-039) because a toast does not want a surface behind it;
- the pill's input region had to cover the toast stack, which is what DI-030 and DI-036 were about;
- `forceVisible` existed in part to keep the island up for a surface that did not need the island.

Each of those is cheap on its own. Together they are a pill pretending to be a floating stack.

**The change.**

1. `NotificationToast` becomes self-contained: it owns its column, its `reservedHeight` hold and
   its per-card shadows, and it is declared next to `AlertStack` rather than inside `pill`.
2. `NotificationView` becomes the centre only.
3. One base position, `stacksTop`, with `toastStackTop` and `alertStackTop` derived from it (toasts
   above alerts), and `stacksLift` for the closed-island case. The window reserves from the open
   positions, which are always the lower ones, so opening the island cannot resize the surface.
4. The toast stack gets its own `Region { item: toastStack }` in the window mask.

**Affected files.** `modules/notifications/NotificationToast.qml` (rewritten),
`modules/notifications/NotificationView.qml` (centre only),
`modules/island/IslandModule.qml` (geometry, mask, pill size, chrome, placement),
`services/NotificationService.qml` (`syncVisibility`, `closeSurfaces`, toast mutators),
`config/Config.qml` (`notificationToastWidth` is now the card width),
`scripts/island-probe.js` (`notify` asserts the new invariant).

**Benefits.** The hijack is gone. Three properties and a chrome-hiding mechanism disappear with it.
The pill now has exactly one notification branch instead of two, and "is the pill showing a
notification surface?" has one unambiguous answer.

**Regressions / trade-offs.**

- Toast removal is still immediate — the delegate is destroyed the frame the service drops the
  notification, so toasts have no close animation while alert cards do. Pre-existing, but it is now
  visible as an inconsistency because the two stacks sit next to each other. Belongs to the
  deferred animation work.
- The toast stack is 344 wide where the morphed pill was 388. It was 364 first — the card width
  unchanged and only the padding around it gone — and then 344, which is the control centre's own
  width (`Config.cardWidth`, derived from `controlWidth + 2*controlPadding`). Every card that
  floats below the pill shares it now, alerts and OSDs included, so a card that pops under an open
  panel lines up with its edges instead of being a narrower pill under a wider one.
- Two stacks in the alert region means two things that can push each other. Ordered deliberately
  (toasts above alerts) so an arriving OSD moves nothing.

**Test plan.** `node scripts/island-probe.js notify` (window height constant **and** island
untouched); a toast with the island closed must not open it; a toast with the island open on another
view must not change the view or the pill; the centre must still morph the pill to 428x660; both
stacks must be in the input region. All verified — numbers in DI-041.

---

## 4. Phasing

Ordered so that each phase leaves the island working and is independently verifiable. Dependencies
are real: re-enabling gestures (R-D1 part 1) before removing overlay interception (R-A1) would
re-create the hover competition the current guard was added for.

| Phase | Changes | Closes | Why here |
|---|---|---|---|
| **0** | R-F3 (debug IPC), commit the probe scripts | — | Makes every later phase verifiable. No behaviour change. |
| **1** | R-A1 (one surface at a time) | DI-006, DI-007, DI-008 | Highest value for the smallest blast radius; independent of the state machine. Needs R-E1 first for any surface with live state. |
| **1b** | R-E1 (state out of `ActionsView`) | DI-016 | Prerequisite for unloading surfaces; do it inside phase 1. |
| **2** | R-C3 (window height) | DI-003, DI-010 | Self-contained arithmetic fix; large felt improvement, very low risk. |
| **3** | R-A2 (overlay layer, one tooltip) | DI-001, DI-009, DI-012, DI-013 | Lets the panel clip unconditionally, which phase 5 depends on. |
| **4** | R-B1 (state machine + transition lifecycle) | DI-014 | Groundwork for phase 5; the largest change, deliberately after the quick wins. |
| **5** | R-C1 + R-C2 (panel/content split, pre-resolved targets) | DI-004, DI-002(a), DI-017, DI-020 | Needs unconditional clipping (3) and a transition lifecycle (4). |
| **6** | R-D1 (input mode, gestures) | DI-005, DI-011, DI-018 | Safe only after 1 and 3 remove hover competition. Needs the §6 Q1 decision. |
| **7** | R-F1 (animation vocabulary), R-F2 (guards) | DI-002(b), DI-015 | Mechanical sweep, last, so it covers whatever the earlier phases wrote. |
| **8** | R-G1 (toasts become an alert surface) | DI-041 | Not in the original plan — it came out of the UX work after phase 7, once the pill's notification branches were the last place a surface was pretending to be something else. |

Each phase ends with: the verification steps named in its changes, a note in
`DYNAMIC_ISLAND_ISSUES.md` moving the issues it closes to `FIXED` **only after runtime
verification**, and an update to the agent guide.

---

## 5. Risk register

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| R-A1's surface hiding re-introduces the scene-graph rebuild hitch | medium | medium | Keep-warm the panel/toast; enter the hidden state one frame before the morph; measure frame timing before/after, do not assume. |
| R-B1 transcribes the view priority chain subtly wrongly | medium | high | Transcribe as one function with a table of current behaviour; keep `IslandService.view` as a read-only alias; test every overlay/peek interleaving (notification peek during a recording, workspace peek over status, speech during media). |
| R-C2 changes how a view looks while leaving (clipped vs. panel held wide) | high | low-medium | It is an intended change; get the user's eye on it early (§6 Q2) and keep the half-and-half fallback ready. |
| R-C1 changes an individual view's size during transcription | medium | low | Record all seven settled widths first (listed in R-C1) and assert them unchanged. |
| R-F1's mechanical sweep changes one animation by accident | medium | low | Own commit, nothing else in it, diff the duration inventory before/after. |
| R-D1 option (c) adds a mode users find confusing | medium | medium | Make the mode visible (the selection ring already is); decide with the user before building. |
| Hot-reload masks a bug that only appears on a cold start | low | medium | Verify each phase after a full Quickshell restart, not only a QML reload — the Wayland surface and input region are only recreated then. |
| Regression in the alert subsystem, which is currently healthy | low | medium | Alerts are touched only by R-C3 (`AlertStack.y`) and R-F1/R-F2; keep them out of the other phases. |

---

## 6. Design decisions

All five settled with the user on 2026-12-02. Q1–Q3 and Q5 were answered directly; Q4 stands on its
stated default and may be revisited when R-A2 is built.

**Q1 — What should pinning mean?** (R-D1 part 2.) → **Two distinct modes.**

- **Pinned** — stays open, dims the backdrop, **pointer fully live** (`WlrKeyboardFocus.OnDemand`),
  backdrop click dismisses. This is what Super+I gives.
- **Keyboard mode** — entered explicitly (a second Super+I), sets `Exclusive`, shows the selection
  ring, arrow keys / Enter / Escape drive the island. The pointer is understood to be inert here,
  which is a compositor constraint rather than a choice.
- `criticalOpen` (auto-pin on a critical window, currently excluded from both dim and keyboard)
  becomes a natural third case of the same mode enum rather than a special case bolted onto
  `pinned`.
- The mode must be visible to the user. The selection ring already distinguishes keyboard mode;
  confirm during implementation that it is a sufficient indicator on its own.
- Worth doing alongside: report the `Exclusive`-suppresses-pointer behaviour upstream
  (option (d) of the original question). It is undocumented by Quickshell and may be a Hyprland bug.

**Q2 — Mid-transition width behaviour.** (R-C2.) → **Clip it; fully symmetric.** The panel animates
straight to the incoming surface's width in one pass, identical in both directions; the outgoing
content is clipped by the shrinking edge as it slides away. The "hold half, then ease" fallback is
*not* being built — but it is recorded here in case the clipped version reads badly in practice.

**Q3 — Should the status view remain unreachable by scrolling?** → **Keep it as an overlay.** No
behaviour change: it stays reachable only through the compact status indicator and stays out of the
scroll cycle. R-B1 still fixes the overlay path properly (position and opacity driven together
instead of one snapping while the other eases), it just does not promote status to a conveyor view.
This means the surface/conveyor axis split must keep a clean overlay path rather than treating
overlays as a transitional special case to be eliminated.

**Q4 — Tooltips during transitions.** (R-A2.) → **Hide on transition start, re-arm on finish**
(stated default, not separately contested). When a control carrying an open tooltip slides on the
conveyor, the bubble hides rather than animating along in overlay coordinates: the thing it
describes is moving away. Revisit if it feels abrupt once the overlay layer exists.

**Q6 — The transition lifecycle (raised during implementation, not in the original review).**
→ **Declined; the timers stay.** Replacing six unconditional `duration + 20` timers with a
convergence-watching `transitionFinished` signal would introduce a failure mode they do not have
(a value that never settles exactly means the signal never fires and the pill never parks), for no
user-visible benefit — every reported symptom that traced partly to the missing lifecycle was
fixed directly. Recorded in full in DI-014. Revisit only with a bug that actually traces there.

**Q1 follow-up — still worth running.** The `OnDemand`-plus-click experiment was never performed.
If a click does grant keyboard focus while leaving the pointer live, the two-mode design could
collapse into no modes at all. The current implementation works and is not blocked on it, but it
would be a simplification. Test: set `keyboardFocus` to `OnDemand` unconditionally, pin, click the
island once, then try the arrow keys and the mouse.

**Q5 — Scope of R-F1.** → **Land it as the last phase**, in its own commit touching nothing else.
DI-002 is one of the seven reported issues and the animation vocabulary is the half of it that R-C2
does not address; running it last means it covers whatever the earlier phases wrote.

---

## 7. Explicitly not proposed

Recorded so these are not revisited without reason:

- **Rewriting the alert subsystem.** It is well separated and healthy. Only `AlertStack.y`
  (R-C3) and the animation sweep touch it.
- **Replacing the three-piece pill background.** The cap/fill/cap decomposition
  (`IslandModule.qml:1002-1056`) solves a real problem — a single rounded `Rectangle` reads as an
  oval while width and height animate together — and its comments explain it well. Keep verbatim.
- **Moving tooltips to their own `PanelWindow`.** Heavier, and an overlay layer inside the existing
  window is sufficient once the panel's clip is honest.
- **Hand-rolled mask regions.** `Region { item: ... }` is correct and was measured correct
  (DI-019). Do not revert to explicit geometry.
- **Abstracting the five indicators or the common buttons further.** They are fine. `IconButton` and
  `ToggleButton` are near-duplicates, but merging them saves ~40 lines and buys nothing; L1 in
  `RULES.md` says extract on second use, not deduplicate for its own sake.
- **Reducing line counts as a goal.** `IslandModule.qml` is 1338 lines and will get smaller as a
  *consequence* of R-A1/R-C1/R-B1, not as an aim.

---

## 8. Architectural decisions log

Decisions are recorded here as they are made, with the reasoning, so later work does not relitigate
them.

| Date | Decision | Reasoning |
|---|---|---|
| 2026-12-02 | `enabled: false` is not an acceptable way to deactivate a subtree; use `visible: false` or unload | Measured: descendant `MouseArea`s stay effectively enabled under a disabled ancestor and keep owning pointer input (DI-008). |
| 2026-12-02 | The devicePixelRatio input-region hypothesis is rejected | Measured: the committed input region matches item geometry exactly at scale 1, where the hypothesised transform is the identity (DI-019). |
| 2026-12-02 | Panel clipping is non-negotiable; anything that must escape lives in an overlay | Disabling the clip to let one view's tooltips out is what makes DI-001 visible. |
| ~~2026-12-02~~ **superseded** | ~~Pinning splits into two modes~~ | Premise was false — see the row below. |
| 2026-12-02 | One model: focus follows the opening gesture. `committed` + `keyboardFirst` replace `pinned` + `keyboardMode`; Super+Tab and Tab deleted | DI-025. `OnDemand` gives keyboard *and* pointer after one click (measured), so the modes were unnecessary. |
| 2026-12-02 | The dim means "your keystrokes go here" and is driven by observed `activeFocus`, never a mode flag | DI-025. A mode flag let the screen look modal while the keyboard was still with the app behind, which is how input leaked. |
| 2026-12-02 | A deliberate interaction commits the island; ambient opens still auto-hide (4s) | DI-026. Removing the timeout entirely would let a stray mouse pass leave a panel up; a geometric grace region would need a dead click-band around the island. |
| 2026-12-02 | Panel width animates straight to the incoming surface's width in both directions; outgoing content is clipped | Q2. Makes expansion and contraction the same operation and removes the last animated value used as a layout input (DI-004). |
| 2026-12-02 | The status view stays an overlay, out of the scroll cycle | Q3. Deliberate interaction design; the surface/conveyor split must therefore keep a first-class overlay path, not treat overlays as a special case to be eliminated. |
| 2026-12-05 | Actions live in one catalogue (`services/ActionsCatalog.qml`), read by the island's actions row, the launcher's actions mode and the `actions` IPC | `LauncherService` had declared an `actions` mode `ready: false` with nothing to fill it from — a second consumer, which is what L1 requires before extracting. Not done for deduplication, which §7 rules out as a goal. |
| 2026-12-05 | A catalogue node is a QObject (`IslandAction`), never a JS object literal | A toggle's `active` has to stay a live binding, and a binding needs a QObject to live on. `MenuView.appRows` gets away with `{text, run}` literals only because that array is rebuilt wholesale when its inputs change; rebuilding an action row on every toggle would destroy the press state and the colour animation mid-click. |
| 2026-12-05 | An action's dotted id mirrors its place in the tree, and the island's navigation path is derived by splitting it | Replaces `IslandService.parentSub`, a hand-written parent map that existed only because the open submenu was a flat string with no way to say what it hung off — and which would have needed a new entry for every submenu added. |
| 2026-12-05 | An action that cannot run is drawn dim and swallows its click (`IslandAction.ready`); hiding (`shown`) is reserved for hardware that is absent | A button that looks live and silently does nothing is what most of the old actions row was. The split matches ControlView's, which already dims on `interactive` and hides on hardware-present. |
| 2026-12-05 | The catalogue is **not** the "abstracting the common buttons further" that §7 rules out | It neither merges nor replaces `IconButton`, `ToggleButton` or `HoldToConfirmButton`; a node's `kind` selects between them unchanged. The one control it did add, `ActionCycleButton`, is `ActionsView`'s own `TimerButton` moved out, not a new widget. |
| 2026-12-05 | The launcher is one fixed width (`Config.launcherWidth`, 380) in every mode, not measured from its content | The old `FontMetrics` measurement made the panel's width a function of the longest row on screen, so entering a mode resized it and so did a query narrowing to a shorter app name. 380 is what that measurement already came to for the mode list, which is the surface every mode is entered from. Rows already elide, so one width costs nothing. Deletes `launcherMinWidth`/`launcherMaxWidth`, `rowsWidth`, `inputWidth` and both `FontMetrics`. |
| 2026-12-05 | Clipboard image clips are drawn from clipcat's own on-disk history, joined to the `list` output on the clip's timestamp | `clipcatctl get` returns the same `[image/png …]` placeholder as `list` for an image clip, so the CLI is not a route to the pixels and gRPC is not one this shell can speak. The persisted history has the bytes: one PNG per image clip under `images/`, named by content hash. The clip *id* is a hash clipcat does not store there, so order and id are both unavailable as joins — the nanosecond timestamp is in both the index and the preview, and matches exactly. Gated on `header.json`'s `"schema": 2`. |
| 2026-12-05 | That index walk resynchronises on a bad record instead of stopping | Measured over a 1,900-record history: three large clips declare more data than they store, and a strict walk lands mid-text after the first and finds 4 of 16 image records. Stepping forward a byte at a time until the layout fits again finds all 16 with one resync, in a few milliseconds over 1.6 MB. `readRecord` validates every field rather than just reading it, which is what keeps the resync off noise — and a false positive would still have to carry 32 bytes under an `image/*` mime *and* collide with a listed clip's exact nanosecond to mislead. |
| 2026-12-05 | A launcher row declares its second action with `secondaryIcon`, which is what puts a button on it; `secondaryDestroys` reddens that button's hover | Shift+Enter and right-click already reached `activateSecondary`, but nothing on screen said a row had a second action. Two modes now do something useful with it (emoji copies, clipboard drops the clip), which is the second consumer L1 asks for. The button is gated on `selected`, not hover: `IconButton`'s hover is a `MouseArea`'s and therefore single-winner, so a hover-gated button takes the hover that was keeping it visible and flickers. |
| 2026-12-05 | The button is a `Loader` with `active: hasSecondary`, and the slot is reserved by `hasSecondary` rather than by the button's own `visible` | `active`, because `Icon` resolves its path whether or not it is visible — an unused button on every app and mode row asked the icon set for `.svg` and logged the failed read, 43 of them for one pass through the modes. Reserved by `hasSecondary`, because an invisible item still occupies its anchors, so the label does not re-elide when the button appears on selection. |
| 2026-12-05 | Picking an emoji **types** it (`wtype`); copying it is the second action | The clipboard route costs two more keystrokes and throws away whatever was on the clipboard, which is often the thing you were about to paste. The delay (`Config.typeFocusDelay`, 250ms) is `wtype -s` rather than a QML `Timer`, so the wait needs no timer on the shell's side: wtype sleeps after connecting, once the compositor has refocused the window underneath. Measured in a nested Hyprland: `wantsKeyboard` falls within 60ms of activation and `keyboardHeld` by 100ms. |
| 2026-12-05 | …and it runs as a `Process`, not `execDetached` | Detached, a wtype that could not do its job reported to nobody — no exit code, no stderr — so "the emoji did not appear" could not be told apart from "wtype never ran" or "the compositor refused the virtual keyboard". Nothing is gained by detaching: the island hiding does not end the process, only the surface goes away while the shell stays. The exit code and stderr are published to `launcher state`, which is the only place they can be read — by the time wtype runs, the surface that could have shown an error is gone. |
| 2026-12-05 | clipcat needs `[watcher] filter_text_min_length = 0` for the emoji mode's copy to reach the history | The default is 1 and the test is `length > min`, so single-character clips were dropped outright — which is nearly every emoji. Measured against a second clipcatd on a throwaway socket and history: 0 captures `😀` and `Z`, 1 drops both. Not a shell bug; the symptom was a copied emoji that pasted correctly and then could not be found again. |
| 2026-12-05 | The calculator and the shell keep a history in one `HistoryService`, keyed by mode and persisted to `Quickshell.stateDir` | Two consumers wanting the same thing — an ordered, deduplicated, capped set of lines kept across restarts — which is the second use L1 asks for before extracting. Lines are remembered on *activation*, never per keystroke: a history is what you used, not what you passed through, and remembering every state of "1+" would bury the one entry worth having. The file is read through a blocking `FileView` from `prepareMode`, not lazily from whatever touches it first — a lazy read would put a file read and two property writes inside the `results` binding, and a `remember` that ran before the read would write its one new line over everything already there. |
| 2026-12-05 | A history row's action is to put its line back in the field (`kind: "recent"`, `fill`), not to re-run it | A past expression is a starting point, not an answer, and a command you ran before usually wants one argument changed. The mode's own Enter then does what it always does — copy the result, run the line — so the history adds a way *into* a mode without adding a second way to act in it. The caret lands at the end, which is where editing starts. |
| 2026-12-05 | Emoji is a grid; the difference is one column count and nothing else | An emoji *is* its own label, so a name and a keyword line beside it is three lines of text to read before recognising what you were already looking at — eight at a time out of nineteen hundred. `LauncherService.columns` is the whole of it: results stay one flat list, the window stays a slice, the selection stays an index, so the grid is a layout the view picks rather than a second kind of result with its own navigation. Only `pageSize`, the step Up/Down takes, and `fetchLimit` follow from it. |
| 2026-12-05 | The grid takes Left/Right for navigation; every list mode leaves them to the caret | A launcher whose arrows cannot walk back into a typo is worse than one without grid navigation, so the keys are claimed in exactly the one mode where a horizontal step means something on screen — and where you search by typing a word and then looking, not by editing. The grid also drops the count for the selected emoji's *name*: in a grid the count is the thing you can see and the name is the thing you cannot. |
| 2026-12-05 | `windowStart` is held on a column boundary | A grid that scrolls by single results renumbers its columns under the selection: the same emoji moves sideways by one each time the window advances, which reads as shearing rather than scrolling. A no-op in every list mode, where there is one column. |
| 2026-12-05 | Clearing the clipboard is a `HoldToConfirmButton` in the input row, not a row in the list | It is the one control that acts on a mode rather than on a result, so it has no row to belong to. Held rather than clicked because there are hundreds of clips behind it and clipcat has no undo — which is the decision `HoldToConfirmButton` already exists for, and it is already a circle. |
| 2026-12-06 | Grid cells are placed by arithmetic in a plain `Item`, not by a positioner | `Grid` does not lay out here, and neither does a `Column` of `Row`s: cells were created correctly sized and left stacked at (0, 0) — the Column-of-Rows variant placed cells within each line and then left every line at y=0. Found only through `islandDebug scene`, because a stack of 48 emoji looks like one emoji. `index % columns` across and `index / columns` down is all a fixed-size grid needs, has nothing to negotiate, and cannot decline to run. |
| 2026-12-06 | `ensureVisible` windows in lines, not in results | Scrolling a grid by single results renumbers its columns under the selection — the same tile slides sideways by one each time the window advances, which reads as shearing. Rounding a result-based window down to a column boundary afterwards fixes the shear but can push the selection out of view when the page is only a line or two deep. Lines have neither problem and collapse to the old arithmetic for list modes, where a line is a row. |
| 2026-12-06 | The wallpaper mode is a 3×3 grid at `launcherWidth`, like every other mode | A horizontal strip at a wider-than-normal width was built and rejected: the launcher is one shape, and a mode that changes the panel's width to suit itself is a second shape. Three across at 380 gives a 121×68 tile, and 16:9 because that is the shape of the thing being chosen — a square thumbnail of a wide picture is a crop, and a crop is not what ends up on screen. |
| 2026-12-06 | One ring on a wallpaper tile, and it means keyboard focus — the mode opens with focus on the wallpaper in use | Ringing the current wallpaper *and* the selection produced two outlines that could not be told apart. One outline on a grid of pictures can only mean one thing, so it means focus, and "which one is up" is answered by where focus starts instead. Focus is an outline rather than the brightness bed the rows and emoji cells use, because a translucent bed over a photograph is nearly invisible and tinting the picture changes the thing being judged. |
| 2026-12-06 | Opening on the current wallpaper is a consumed one-shot (`pendingCurrent`), not a binding | The index is not known yet when the mode is entered — the first entry of a session is still scanning the directory — so it is applied from `onResultsChanged` once rows exist. Consumed rather than re-applied, or arrowing away from the current wallpaper would snap straight back to it on the next rebuild. |
| 2026-12-06 | The wallpaper list comes from `ls -1`, not `find` | The `find` on this system is bfs, which returned nothing at all for `-maxdepth 1 -type f` on that directory (measured). `ls -1` is what the shell's other directory probes already use, and for one flat directory it is the simpler tool. |
| 2026-12-02 | Tooltips hide on transition start and re-arm on finish | Q4 (default, uncontested). The described control is moving away; simpler than animating bubbles in overlay coordinates. |
| 2026-12-02 | The animation vocabulary sweep lands last, in its own commit | Q5. It must cover whatever the earlier phases write. |
| 2026-12-02 | Surface deactivation is `visible: active \|\| opacity > 0.001`, not unloading | Phase 1. The simplest change that restores the invariant; unloading was unnecessary and would have required the DI-016 state migration first. Measured: no rebuild hitch. |
| 2026-12-02 | Debug tooling is a `Scope`, never an `Item` | Phase 0. A full-window `HoverHandler` probe made the entire island hover-dead during the investigation — instrumentation must not be able to affect what it measures. |
| 2026-12-02 | The one-visible-surface invariant is asserted on `visible`, never `enabled` | Phase 0/1. DI-008 proved effective-enable does not reliably propagate to descendants with their own `enabled` bindings. |
| 2026-12-02 | Phase 1b (R-E1) deferred from before phase 1 to before phase 5 | Phase 1 unloads nothing stateful, so the migration was not yet a prerequisite. It becomes one for slot-level unloading. |
| 2026-12-02 | One shared tooltip request + one overlay bubble, not a bubble per Tooltip | Phase 3. One cursor means one tooltip; per-instance bubbles made every control solve positioning, clipping escape and lifetime for itself. |
| 2026-12-02 | A Tooltip's HoverHandler is attached to its host imperatively in `Component.onCompleted` | Phase 3. Measured: a host-sized tooltip item blocks the host, and a declarative `parent:` binding never registers. |
| 2026-12-02 | The keyboard selection ring stays inside the panel | Phase 3. It outlines a control that rides the conveyor, so it must be clipped with it. |
| 2026-12-02 | `alertStackTop` is the single source of truth for where the alert stack begins | Phase 2. The window height and the stack position were two expressions that agreed on one value and disagreed on the other; deriving both from one binding is what makes the double-count unrepresentable. |
| 2026-12-02 | Generalised: `stacksTop` is the single source of truth for where *every* floating stack begins, and a stack contributes to the window height only while it has cards | R-G1. The toast stack joined the alert region, so there are two stacks to place. An empty stack still has a top, and reserving `shadowRoom` under it resized the surface by 12px for cards that did not exist. |
| 2026-12-02 | A toast is an alert, not an island surface. Only the notification *centre* morphs the pill | R-G1 / DI-041. A surface that arrives unbidden and leaves on its own must not take the island away from what the user put it on. The pill's chrome-hiding, second width branch and extended input region were all workarounds for the wrong home. |
| 2026-12-02 | Toasts borrow the alert *region and behaviour*, not `AlertService` | R-G1. The registry takes one static `Component` per key and revives rather than stacks; toasts are N simultaneous cards whose content and lifetime belong to the notification server. |
| 2026-12-02 | Toasts sit above alerts in the stack order | R-G1. A toast is read and may have an action clicked; an OSD is glanceable. Alerts on top would let a volume tap shove a notification out from under the cursor. |
| 2026-12-06 | Every scroller that moves by whole units measures *travel* (`modules/common/WheelStepper.qml`), rather than acting once per wheel event | One wheel event is one notch, so per-event handling is exactly right for a wheel and unusable on a touchpad: the compositor reports high-resolution scrolling as dozens of small `pixelDelta`s per swipe, so one gesture paged the control centre's grid to its far end, ran an icon's menu past its last row, and took a slider from silent to full. Measured against `input:touchpad:scroll_factor = 0.7`: a comfortable swipe is a couple of hundred pixels, so `scrollStepPixels` 40 steps a list a handful of rows and `scrollPageStepPixels` 100 turns a page or two. The island's view cycle keeps its own debounce instead (`cycleScroll`) because one flick must never cross two views — a *rate* is wrong there and right everywhere else. |
| 2026-12-06 | A gesture's leftover travel is rounded at the settle, not carried and not dropped | Carrying it makes the next swipe step early, which reads as the scroll being inconsistent rather than as arithmetic. Dropping it makes a flick — the smallest deliberate scroll there is, and the one a wheel answers immediately — do nothing at all. Past half a step it becomes one step, below that it is forgotten. |
| 2026-12-06 | The control centre's toggle grid keeps every tile in the keyboard ring and lets the *page follow the ring* (`keyboardReveal`), instead of hiding the tiles a page at a time | Off-page tiles were `visible: false` on DI-008's reasoning — one flag removing them from the pointer's reach and the ring's together — and the cost was that seven of the thirteen settings had no keyboard route at all: the only way to the Tailscale tile was to scroll the grid with a pointer. The pointer's reach never depended on the flag anyway, which is what makes this safe: a page is a whole `pageStride` from the next, so an off-page tile is outside the panel and therefore outside the window's input mask, and the compositor does not deliver a point over one to this window. Paging also stops rebuilding the ring mid-gesture, so `ringContents` no longer mentions it. |
| 2026-12-06 | `keyboardReveal(item)` / `keyboardRetarget(item)` are view-level ring hooks, duck-typed like every other keyboard opt-in | The two halves of one invariant — the ring's target is something the user can see — and each is only answerable by the view: which page a tile is on, and which tile now stands where one stood. The alternative was teaching `IslandModule` about pages, which is the shape of DI-017 (a surface's own layout as a special case in the island's geometry). |
| 2026-12-06 | A continuous control is *engaged* with Enter before the arrow keys move its value | A slider that claimed all four arrows the moment the ring landed on it left no key to move on with, so Tab was the only way to the mic slider or back to the grid — which is the bug as reported. Enter is free to take: a slider's `clicked` deliberately ignores the ring's activation (Enter must not jump the value to the pointer's position), so Enter on one did nothing at all. Escape steps out as well, which is the one further exception to "Escape closes from any depth" — an engaged control is a mode, and the key that leaves a mode must leave that one. The mode has a visible sign (a heavier ring) and a readable one (`islandDebug geom .keyboard.engaged`), because a mode with neither is a mode the user cannot tell they are in. |
| 2026-12-06 | A windowed list scrolls under the ring at its edge (`keyboardScroll`), rather than the ring wrapping | An icon's menu and a device list create items only for the rows on screen — the thing that keeps the ring walking exactly what the user can see — so the ring had nothing to walk onto past the window and wrapped to the top, which looks exactly like a list that ends there. A seventh audio device and a tenth menu entry had no keyboard route. The edge test is "is there a reachable row beyond me", not an index comparison: a separator and an entry the application greyed out are rows that are not ring targets. |
| ~~2026-12-06~~ **superseded** | ~~`ControlToggle` declares `keyboardSkip: !interactive`~~ | Skipping a dead tile took the grid's whole last page out of the ring with it — see the row below. |
| 2026-12-06 | On a surface that declares `keyboardSpatial`, an arrow key is a direction on screen, resolved geometrically against the ring's mapped boxes — not a step through collection order | The control centre is laid out in two dimensions, so collection order sent Down from the first tile to the second — the tile to its *right* — and Right from there back to the left of the row below. Reported as janky, and it is: the keys name directions and the ring did not follow them. Two passes, the first requiring overlap on the perpendicular axis (same row sideways, same column vertically) so Right on a top-row tile cannot leave the grid for the power button in the corner; the second, vertical only, dropping that requirement so Up from the bottom-left tile still reaches the power button. Not done sideways, because the nearest thing right of the grid's bottom row is a mute toggle two rows down. Opt-in per surface: a menu is a vertical list in collection order by construction, and its Up/Down also drive the window it scrolls. |
| 2026-12-06 | An edge holds still rather than wrapping, and Tab remains the only key that walks the whole ring in order | Wrapping round to the far side of the panel is the same failure as collection order: the key says "right" and the selection appears somewhere that is not to the right. A 2D surface has edges and the arrows should say so. |
| 2026-12-06 | Paging the grid from the keyboard falls out of the geometry; `keyboardPageStep` only covers the rows a short page does not have | Off-page tiles are in the ring and the move reads their *mapped* positions, so the tile to the right of the last column really is the next page's first column, one page-width away — and `revealSelection()` pages the grid to show whatever the ring selected. No special case, no page arithmetic in `IslandModule`. The hook exists because thirteen tiles over three pages of six leaves the last page one tile deep: Right from the bottom row had nothing in its row to find, so the third page was reachable only from the top one. |
| 2026-12-06 | `ControlToggle` splits `clicked` (the input event) from `activated` (the action), and swallows the activation when it is not `interactive` — rather than opting dead tiles out of the ring | Skipping them, which is what the previous row tried, took the grid's last page out of the ring with it: both input placeholders live there, so the keyboard could page once and then had nowhere to go — reported as "i can only scroll once ... and not the entire 3". Swallowing keeps the page reachable, keeps the pointer and the keyboard agreeing in one place, and keeps readable the one thing a tile can say that a bare circle could not: *why* it cannot be used. |
| 2026-12-06 | `islandDebug ring` reports a fresh keyboard walk — targets, panel-space geometry, declared opt-ins, selection | Keyboard navigation was the one part of the island that could not be measured: `keyboardItems` is only refreshed while the island holds the keyboard, and a headless sway with no input devices never grants keyboard focus at all (so `handleKey` is unreachable there, and driving the real session's keyboard is off limits). A fresh walk needs no focus, and because it reports the same boxes `moveSpatial` reads, every directional move can be verified by re-running the scoring against it — which is how the grid's navigation was checked on all three pages and with a device list open, rather than by pressing keys and watching. R-F3's principle, applied to the one subsystem it had not covered. |
| 2026-12-06 | Emoji searches return every match, and an empty query returns the whole set, instead of stopping at `fetchLimit` | The provider was loading 1,914 emoji and the launcher was showing the first 144: past three pages the rest were unreachable, which is a browsing mode that cannot browse. Emoji is the one mode whose whole data set is worth walking, and the windowed list means the full result array costs objects, not delegates. `fetchLimit` stays for the modes where a cap is a cheap way not to list the world on every keystroke; for emoji, 0 means no cap. |
| 2026-12-06 | Emoji search folds the name for matching, and requires every token to match name or keyword | Two gaps found while making the set browsable: CLDR names are lower-case except the flags ("flag: Japan"), so every country name was unfindable by search; and a single-substring test made "smiling face" a phrase lookup rather than two narrowing words. The displayed name keeps its capitals; a lower-cased copy is for search. PageUp/PageDown/Home/End turn the grid a page at a time and to either end, because a wheel is not a way through 1,914 cells. |
| 2026-12-06 | The island's actions view is deleted, and the control centre is the only home for the catalogue: actions are tiles in its grid, and a *group* of actions opens as the panel's second level | The view was a row of 24px circles two scrolls away, with submenus that swapped the row in place — and the argument that turned the quick toggles into tiles ("a circle can say a glyph is lit and nothing else") was never about toggles. "Record screen · Fullscreen", "Screenshot · Timer 3s", "Theme · Dim" are exactly what a tile is for. The cycle is three views of *status* now, and everything that acts on the machine is one surface away behind the connectivity indicator. `ActionsView`, `ActionRow`, `ActionButton`, `ActionCycleButton`, `IslandService.actionsPath`/`enterActions`/`leaveActions`/`resetActions`/`recordingView`, `ActionsService.currentNode`/`rows`/`atRoot`/`ancestors`/`pathTo` and `ControlService.powerOpen` all went with it. |
| 2026-12-06 | A group is a *view* (`ControlGroupView`), not a strip of circles under the grid | The strip was built first and rejected: it reproduced the row the merge set out to delete, one level down, and four to six actions with names, hints and current values are a list — which wants the surface rather than a 24px-tall sliver of it. So the grid and sliders slide out to the left, the group arrives from the right at its own height, and the pill morphs around it. Rows carry a circle, the name, the catalogue's own hint line, and on the right what the action is *set to* (a tick, a cycle's value, a chevron into a nested group), which is a tile's anatomy laid out as a row. |
| 2026-12-06 | A destructive row confirms with a fill that sweeps across it, not a ring around a circle | Same gesture, same 900ms, same drain on early release, and the same `beginHold`/`endHold`/`held` contract `HoldToConfirmButton` publishes — so a held Enter confirms through the keyboard ring exactly as the pointer does. Only the drawing changes, because a ring is the right shape for a 24px button and the wrong one for a 40px row. |
| 2026-12-06 | Leaving a group is the island's own back (Escape, Backspace, right click on the backdrop); the view carries no back button | The rule that no island surface carries one is what keeps `back()` the single implementation of the stack, and a group is not special enough to be the exception. The panel's background tap, which dismisses a device list, deliberately does nothing while a group is up: the group fills the panel, so there is no "outside" inside it. |
| 2026-12-06 | The grid is four rows per page, not three | Nineteen tiles over three rows is four pages with one tile on the last — the shape that made both the scroll and the keyboard feel like they had run out of grid — and over four rows it is three pages with the last two thirds full. Fewer pages is also less hunting: a page of a paged grid is a thing you have to go and look at. |
| 2026-12-06 | A running recording is a conditional indicator in the default view, not an island that has been commandeered | `recordingView` parked the whole island on the recording's submenu for as long as it ran: that is how the stop button stayed reachable, and also how a recording took the island away from whatever you had it on. `CaptureIndicator` is the compact row's sixth widget — present only while something records, breathing while it runs, still while it is paused — and clicking it opens the panel on the group that stops it. A capture you cannot see is the one state in this shell with a real cost attached, so the merge was not allowed to make it invisible. |
| 2026-12-06 | A tile's status line is measured against the tile, with `FontMetrics`, before it is written | "Region, window or screen" is 141px at 11px against the 68px a tile with a chevron has, and would have elided to "Region, wi…"; "Screen recording" is 102px at 12px against 89px. So the labels are "Record screen" and "Record audio", the statuses are short, and the chevron sits level with the *status* line rather than the tile — the label is the control's identity and must not elide, the status already elides by design. Guessing at this was what produced the first draft's unreadable grid. |
| 2026-12-06 | The panel's height counts the Column's own spacing, which it had not been | Measured: with the power row open the panel grew 32px while its content grew 40, so the bottom padding went from 12px to 4px. A section's item height is the row alone and the *panel's* term is the row plus the gap the positioner puts above it — two numbers, named separately, because one of them is what the layout does and the other is what the surface reserves. Fixed while adding the second section rather than after, since the error doubles with two. |
| 2026-12-07 | The control centre splits by *kind*: a **setting** is a tile in the grid, an **action** is a circle in the header. This supersedes the "actions are tiles in its grid" half of the 2026-12-06 merge row; everything else in it stands | The merge's argument was right about what a tile is for and wrong about where an action belongs. Nineteen tiles is three pages, and the five actions among them — screenshot, the two recordings, the colour picker, dictation — landed on pages two and three, so the things most often reached for were a scroll away from a panel that had just opened. An action is also a different kind of control: you ask for it once and it is over, where a setting is a thing you come back to *read*. So the grid is fourteen settings over two pages and the header is six 28px actions plus power, always in the same place and never paged away. The grid keeps the theme, which is a setting that happens to be cycled rather than switched. |
| 2026-12-07 | What a tile's status line printed moves into a **rich tooltip**, not into the header | This is the one thing the move costs and it had to be paid somewhere. A circle cannot say "Region" or "Timer 3s"; a tooltip can say more than the tile ever could, because it is a bubble sized to its content rather than 68px of elided text next to a chevron — so "Mode · Timer · Microphone · Right click: Options" is four rows of `TooltipRows` where the tile had room for one of them. `TooltipRows` drops a row whose value is empty, which is how "wf-recorder: Not installed" appears and nothing else does. Verified by instantiating all three tooltip components under the file's `ComponentBehavior: Bound` pragma: a 233×87 bubble, no scope errors. |
| 2026-12-07 | A recording's **options open on a right click** of its header button; the left click starts and stops | The left click has to stay the thing you reach for — that was true when the tile was the start/stop and is more true for a button in a row of actions. A chevron is what the tile wore instead, and a 28px circle has nowhere to put one. Right click is also already this panel's gesture for "the settings belonging to this control": it is how a slider opens its device list, so there is one gesture to learn rather than two. Shift+Enter is the keyboard's half of the same pair, through `secondaryAction`. The screenshot button is the exception and opens its group on the *left* click, because there are three shots and no mode to default to. |
| 2026-12-07 | `revealGroupOwner` / `slotForGroup` and the tiles' `property string group` are deleted rather than ported | They existed because a group opened from outside the panel (the capture indicator, `actions open capture.video`) could land on a page its owning tile was not on. A header button does not page, so the button a group belongs to is on screen whatever the grid is showing, and its lit tint says which one it is. One invariant fewer to maintain, not a gap. |
| 2026-12-07 | The keyboard asks `interactive` itself, in `IslandModule` (`isInertItem`), before activating, holding or secondary-clicking a ring target | `interactive` gates a control's own `MouseArea` on `visible` (DI-008), which stops the pointer and nothing else: the ring reaches a target by calling `clicked()` on it directly, and a signal emitted from outside never passes through the gate. So a dead control answered Enter while refusing the mouse. Harmless while `IconButton` was never non-interactive in the ring; not harmless now that the header is six action buttons, four of which are dim on this machine for want of grim, slurp, wf-recorder and hyprpicker. Asked in one place rather than fixed per component — the same argument `ControlToggle`'s `clicked`/`activated` split makes from the other side — which also closes the gap the guide had flagged on `ToggleButton`. The ring still *walks* a dead control: it is the one control that can say why it cannot be used. |
| 2026-12-07 | The assistant is a surface of its own (`IslandService.agentOpen`), reached only from the header, and its view says that nothing is answering yet | The button is live and goes somewhere, and the somewhere is candid — which is the honest arrangement of the two available. Dimming the way in says "not now"; this is "not built", and the catalogue's third rule is about saying which. It follows the clock panel's shape exactly (commit, claim the pill, leave through `spawnSurface`) so that nothing about it is special once there is a backend; it carries no service because there is no session, history or transcript to own yet, and it is a compact row rather than a panel because there is nothing to lay out. A conversation changes all three together. |
| 2026-12-07 | **Every slot must be listed in `activeSlotWidth` / `activeSlotHeight` / `activeSlotPadding`** | Measured on the assistant before it was added: the view was shown, took the pill and the one-visible-surface invariant held — and the pill drew **12px wide** with the content clipped out of it, because a slot left out of those three reports nothing and the `Math.max` falls through to zero while that view is the active one. Worth a row because the failure looks like a broken view rather than a missing entry in a list, and because R-C1's whole point is that a view declares its metrics at its slot — which only works if the slot is read. `islandDebug surfaces` now reports the agent slot too, so the next one is visible from outside. |
| 2026-12-07 | The control centre's three pages are one shape — a 2-column tile grid — and a page is a *category* rather than a screenful of overflow | Settled after three attempts, all three kept in the comments because each was right about something: one paged grid of nineteen tiles (the tile was right, the mixing was not — the things reached for most often were two scrolls away), six 28px circles in the header (always in place, and a circle can say a glyph is lit and nothing else), a Tools page of full-width rows (each row said its name, its setting and whether it was running — true, and it cost one page with a layout of its own, a second row component beside the group rows, and a shape that said "not a tile" about controls that behave exactly like tiles). The surviving trade is the readout: a tile has ~87px for a name and ~66px for a status beside a chevron where a row had 190, so the long form moved to the tooltip and the panel widened 300 → 320 to fit "Record screen". |
| 2026-12-07 | A group of actions is its options and nothing else: no header, no per-option hint | A group is entered *from the control it belongs to*, so it opens already explained — a header naming it repeats the tile just pressed, and a hint under each option is the third telling of a context the surface arrived with ("Pick an area with slurp" under "Screenshot region", inside a group opened from a tile saying Screenshot). The catalogue still carries every hint: the launcher's actions mode lists them, and there a row genuinely is read cold out of a search. The surface is now exactly its rows plus padding, so a one-option group is a 64px panel rather than a 64px list under 40px of chrome. |
| 2026-12-07 | The panel is as tall as the page it is showing, reversing "every page is the same height" | Asked for, and the rule it reverses was real: the fixed height existed so nothing below the pager moved when the page changed, and the sliders — the thing reached for most — now shift 56px on a tab click. What keeps it off DI-004 is that the height the pill eases to stays a step function of *which page is showing* (arithmetic on a tile count, never a readback of an animated value) while the pill's own Behavior animates. Two details the numbers forced: the pager's box animates where that steps, because the box is the clip and a clip that stepped would crop the outgoing page's bottom row; and the box holds the taller of the two heights while the slide runs, since height and `x` otherwise reach their targets at the same rate. `ControlTileGrid` counts its own children for the row count — a number kept in step by hand is a number to get wrong. |
| 2026-12-07 | The night light holds a hyprsunset daemon up for the session and changes its *temperature*; it is not the process's lifetime | Measured on hyprsunset 0.4.0 before designing it: the daemon opens an IPC socket and `hyprctl hyprsunset temperature <K>` / `temperature` / `identity` drive and read it. The old shape — `hyprsunset -t 4000` started on and killed off — made the warmth unchangeable while on (the kelvin was a `readonly` constant, because nothing could have applied a new one) and made "what is the screen wearing" unanswerable. Off reads back as 6500, which *is* no shift, so the slider's cold end and the toggle being off agree by construction rather than by coincidence. |
| 2026-12-07 | The night light is the button beside the brightness slider, and its warmth is a third value of `ControlService.menu` | It is a second control over what that slider governs, which is exactly what the mutes beside volume and the mic are — a tile two taps away on another page was a setting, and this is part of the control. Its warmth expands under the brightness row on a right click, the gesture a slider's device list already has, so "there is more behind this control" is not two different gestures in one panel. A third *value* rather than a third flag is what keeps "only one expansion is ever open" true by construction. |
| 2026-12-07 | The theme list lives in `Config.themes` and the theme is a launcher mode, not a control-centre tile | A tile cycled three themes and its chevron opened a group restating the same three, so a fourth entry meant editing three places. Config owns *what there is to choose* (a configuration fact, the file a person edits), ThemeService owns *which is picked* (a session fact), and the mode lists whatever Config holds — six entries now. Each row draws the theme's own colour as a disc, because a colour scheme is recognised by looking at it; the glyph on it is black or white by the swatch's Rec. 601 luma so Light and Dark are both legible. Picking keeps the launcher open, like the wallpaper mode and more so: the surface being judged is the one the launcher sits on. The catalogue's three hardcoded nodes become one that *opens the mode*. |
| 2026-12-07 | `ai.svg` was a Figma export and rendered nothing at all | Its only path carried `fill="{"type":"GRADIENT_ANGULAR",…}"` — a metadata blob, not a colour — behind a `<foreignObject>` holding an HTML `conic-gradient`, which Qt's SVG renderer does not implement; the root was `fill="none"` with no `stroke`, and the file contained no `#{color}` or `currentColor` token, so `Icon.qml` had nothing to substitute and could not have tinted it either. The Assistant control had been drawing an empty circle. **Never paste a Figma export into `assets/icons/`**: copy an existing icon's attribute shape instead, which is the same conclusion the `ry=` buffer-size warning reached from a different direction. |
| 2026-12-07 | `brightnessctl --device` takes a device *name*, never the sysfs path — and a failed `set` exits 0 | The backlight slider had never worked: `BacklightService` passed `/sys/class/backlight/intel_backlight` where `intel_backlight` was wanted, every write answered "Device not found", the optimistic value held for `writeHold` and then the poll restored the old reading — which reads as a UI bug rather than a failed subprocess. Nothing surfaced it because nothing could: the complaint is a line on stdout, the Process collected no output, and a failed *set* still exits 0 (a failed *get* exits 1, which is how it was finally pinned). The Process now collects both streams and publishes `writeFailed`. The general lesson is the second half: **a spawn that succeeded is not a change that landed**, and any service driving hardware through a CLI should read the answer. |
| 2026-12-07 | A Lua-configured Hyprland needs `hyprctl eval 'return hl.device{…}'` to disable an input device; three more obvious forms all fail | `hyprctl keyword device[<name>]:enabled` → "keyword can't work with non-legacy parsers. Use eval."; `hl.config{ device = … }` → "unknown config key 'device.<name>.enabled'"; and `hl.device{…}` through Quickshell's `Hyprland.dispatch` → "expected a dispatcher", because dispatch wraps its argument in `hl.dispatch(<string>)` and a config call is not a dispatcher. Device names are per-machine and come from `hyprctl devices -j`, where a touchpad is a *mouse* told apart by its name. The effect is unverifiable from the shell — `hyprctl devices` lists known devices, not enabled ones — so the service reports the eval's answer and the rest needs a hand on the pad. |
| 2026-12-07 | Neither input-device flag is persisted, and the touchpad toggle is bound to a key | Switching off the pointer you would use to switch it back on is a trap with no undo. Three stacked escape hatches instead: the keybind, the island's keyboard ring reaching the tile, and a shell restart leaving both devices at the compositor's own default. A flag that survived a restart would turn a misclick into a login problem. |
| 2026-12-07 | Keybinds call `actions run <id>`, never a command, and the destructive power actions are a three-modifier chord | One call per bind means a bind and a tile run the same catalogue node, so what a screenshot *does* is one edit in the catalogue and none in the compositor config. The chord is the keyboard's version of the panel's press-and-hold: the catalogue marks logout/hibernate/reboot/shutdown `kind = "confirm"` because each throws away unsaved work, and a single keypress would walk past the confirmation the hold exists to be. |
| 2026-12-07 | Check keybind collisions by expanding the loops in a script; `hyprctl binds` cannot tell you what a Lua bind runs | Lock was `Super+L`, which is already window-focus-right — the `hjkl` loop binds h/j/k/l alongside the arrows, so it would have locked the session instead of moving focus, and it appears as no literal string to grep for. Every Lua bind reports `dispatcher: "__lua"` with an opaque index, so `description` is the only identification, which is why each one has a prefixed description. |
| 2026-12-07 | `pkgs.tesseract` with no override pulls every trained language model | `languages.all` is the default in the nixpkgs wrapper; a plain `nix-shell -p tesseract` was still downloading after two minutes. `enableLanguages = [ "eng" ]` is a few megabytes and is what reading text off a screen needs. |
| 2026-12-07 | A flake sees only git-tracked files, so an untracked module that a profile already enables breaks every rebuild | `modules/wps-office.nix` was on disk and untracked while `profiles/laptop.nix` enabled `my.wps-office`; the host failed to evaluate with "The option `my.wps-office' does not exist". Worth knowing as a *diagnosis*: an option that plainly exists on disk but not to Nix is almost always this. |
| 2026-12-08 | `IslandAction.listed` is a fourth kind of absence: an *option* of an action is not an action, so the launcher does not offer it | Searching "screenshot" returned five rows of which four (the three areas and the timer) only mean anything once you are already looking at the control — they are what the tile's chevron opens. `listed` is the mirror of `onRow`: that one hides a node from the surface drawing its group, this one hides it from the flat searchable list, and the two are independent because the panel and the launcher are answering different questions. Running by id is untouched: the ten unlisted capture nodes stay addressable and three keybinds depend on it. |
| 2026-12-08 | The Connect page's radios and the two mutes are catalogue nodes now | They were the one category of control in the panel with no node behind them, which made "turn Wi-Fi off" the single thing reachable with a pointer and not by name. Routed through the service that owns the *rule* rather than the one that owns the device — RadioService, because switching a radio on is also the gesture that cancels airplane mode. |
| 2026-12-08 | A keybind must be checked by observing what it *does*, not by `actions run`'s return value | Four of the capture binds set a setting and took no picture: `capture.screenshot.region`/`.window`/`.fullscreen` are `kind = "toggle"` nodes that select the area for the next shot, so Shift/Ctrl/Alt+Print silently changed the mode. `run` answered `true` every time, because the node was found, ready and shown — which is all `run` promises. They go through `recorder screenshot <area>` now. Super+Shift+A was the same shape: `audio.start` carries `shown: !audioRecording`, so while recording the node was hidden, `run` declined, and the key could start a recording but never stop one (`recorder toggleAudio` now). The general rule: a node being runnable says nothing about whether it is the node you meant. |
| 2026-12-08 | The Wi-Fi and Bluetooth pickers are *the same slot* as an action group, held as the reserved ids `@wifi` and `@bluetooth` in `ControlService.group` | They open from the same gesture, replace the panel the same way and are left the same way, so "only one second level is ever open" has to stay true by construction — a `detail` property beside `group` would be two flags whose agreement is maintained by whichever changed last, which is exactly what `menu` being one string instead of three booleans already refuses. The sigil is what says "not a catalogue id": `ActionsService.node` returns null for these (which is what `groupShown` switches on), and the catalogue really does have nodes called `wifi` and `bluetooth`, so without it they would collide. |
| 2026-12-08 | The passphrase field is a *sibling* of the picker's rows, never a child of one — and the rows are placed by arithmetic rather than by a positioner | A scan republishes the network list every few seconds, which destroys and rebuilds every delegate, and **destroying an item destroys its children**: a field living inside a row would lose the half-typed password and the keyboard focus with it, mid-entry, for no reason the user could see. The first attempt reparented one shared field into the asking row's slot, which has the same defect by a longer route. So `rowY()` shifts the rows below the asking one down and the field sits beside them, and which SSID is being asked lives in `ControlService.authSsid` for the same reason (DI-016). |
| 2026-12-08 | The picker's passphrase field takes keyboard focus the moment it opens, which is the opposite of the clock panel's task field | Both are right, and the difference is how the surface is reached. The clock panel is reached by *scrolling*, so a field that grabbed the keyboard on arrival would swallow the Up/Down that got you there. The passphrase field is opened by clicking the network you want, so typing is the next thing that happens. `ControlView.inputFocused` has to reach `IslandModule.keyboardActive` either way: reading only its own key handler, the island concludes it has lost the keyboard and starts asserting Exclusive focus, which suppresses pointer delivery for the whole client (DI-031). |
| 2026-12-08 | Disabling the touchscreen goes through the *global* `input:touchdevice:enabled`, not per device — and is read back after every write | Two wins over the per-device form: `hyprctl getoption` answers for a global option, so the service can publish what the compositor actually holds (`applied` in `input-devices state`) instead of trusting a spawn that exited 0 — the backlight's lesson — and it covers a touch device plugged in later with no probe involved. The touchpad cannot follow: this build has no `input:touchpad:enabled` (checked against its own option list), so a pointer is addressed by name, and `getoption device:<name>:enabled` answers "no such option" under the Lua config manager even for a config just applied. That half is published as unverifiable (`touchpadVerified: false`) rather than assumed. |
| 2026-12-08 | A runtime `hyprctl eval` really does re-apply device config, established with a *readable* field as the proxy | The touchpad's `enabled` cannot be read back, so "the call returned ok" was all there was. `hl.device{ name = "power-button", kb_layout = "de" }` changed that keyboard's `active_keymap` in `hyprctl devices -j` from "English (US)" to "German" immediately and back — so an eval re-runs the apply-device-configs pass rather than only storing a value for the next reload, which is the pass `enabled` rides on. The technique generalises: when the field you care about is write-only, prove the *mechanism* with a neighbouring field that is not. |
| 2026-12-08 | A tile's text column is 99px (81 with a chevron), not the 87 written down for months, and the chevron is centred now | The chevron sat level with the status line because a label must not elide and the label appeared to have only 87px — `(controlWidth - 2·padding - tileGap)/2` less the circle and two insets. The padding belongs to the **slot** that holds the view, not to the view, so the grid gets the full `controlWidth`: `islandDebug ring` reports `ControlToggle w=156` and `islandDebug scene` reports the text column at 81 with the chevron's 18px reserved. The wrong figure was conservative, so nothing elided until the chevron had to be paid for — and against the real one exactly one label failed ("Record screen", 85.1 → "Record") plus one that cleared by half a pixel ("Input devices" → "Inputs"). The lesson is the method: measure the *item* with `islandDebug scene`, not the arithmetic you believe produces it. |
| 2026-12-08 | Connecting a paired Bluetooth device also marks it trusted; nothing is trusted on sight | BlueZ will not let an untrusted device *initiate* a connection, so a headset paired without the flag works for one session and then appears dead the next day until something on this machine asks it to connect. Every pairing UI does this silently. Doing it on *connect* rather than for every device BlueZ remembers is the line: flipping a security flag on a device the user has not touched would be the shell deciding something it was not asked to, and connecting one is the user asking. Noticed because this machine's own WH-1000XM4 reads "Paired, not trusted". |
| 2026-12-11 | The dictionary mode is WordNet through a subprocess per word, not a parse of its data files — and not a web API | The three sources were a 36MB parse, a network call and `wn`. Parsing WordNet's four data files in QML to answer "define cosmos" would cost a second of the UI thread and then hold 117,000 synsets for the session, which is the opposite trade to EmojiService's: emoji-test.txt is 5,500 lines and *browsing all of them* is that mode, while a dictionary is asked one word at a time. A web dictionary would have been fewer lines and a worse mode — every other mode in this launcher answers offline, and a row that resolves on one keystroke and spins on the next is not a readout. `wn <word> -over` is one fork, ~15ms, and the nixpkgs binary carries the path to its own database, so nothing has to be linked or pointed at it. Its exit status is **the number of senses found** (`dog` exits 8, an unknown word exits 0), so nothing reads it as success: a broken install is stderr or ToolsService, never an exit code. |
| 2026-12-11 | The dictionary is a list *and* a panel: one 40px row per part of speech, and Enter opens every sense of it as a page of prose that scrolls | A word is two questions of different sizes. "Noun or verb here?" is a two-word answer; "what does it mean?" is a paragraph with usage examples often longer than the gloss. Built the other way first — one row per sense, the definition as the label, rows grown to 80px and wrapped to three lines — which put four elided sentences on screen where two words were wanted, and still could not hold WordNet's examples at any height that fits. So the rows answer the first question and the panel answers the second. The panel is a *level*, not a mode: no prefix could mean "the noun senses of the word I just typed", so it is not in the registry, `goBack()` closes it before touching the mode trail, and typing closes it because a new query is a new question. Capped at `launcherEntryHeight`, which is exactly what `launcherMaxHeight` already reserves for eight rows, so opening an entry never resizes the surface (DI-003). |
| 2026-12-11 | The dictionary's search is fuzzy against WordNet's own 147,000 headwords, and the typo bands rank above the loose ones | `wn` knows a headword or nothing, so "definately" and "dictionry" were empty lists — half of what a dictionary is for is the word you cannot spell. The index files' first column is 1.8MB against the 36MB of synsets behind it, which is what makes the *index* affordable where the data is not: one `sh -c` with `cut`/`grep`/`sort -u` on first entry into the mode, 0.2s, held for the session like CommandService's PATH scan. Ranking: prefix, word-start-in-phrase, substring, **one typo** (a substituted letter or two adjacent swapped, same length and same first letter), then subsequence either way. The typo bands sit above the subsequence ones because the first ordering put them below and "recieve" answered with "protective cover" — which does contain r,e,c,i,e,v,e in order — while "receive" fell below the fold. Measured at ~20ms over 147k words, and the debounce makes that once per word rather than once per keystroke. Not a Levenshtein distance: a real one over 147k words is a visible pause per keystroke, and a substitution or a swap is nearly all of what mistyping a word is. |
| 2026-12-11 | The dictionary's lookup is started by the service *watching* the mode and the query, and a word with no entry is cached as an empty array | Two traps avoided. The lookup cannot live in `matchDictionary`, because that runs inside the `results` binding and a fork there would be a side effect of evaluating a property — once per keystroke. And it cannot be started from `setQuery` alone: the query also changes from a mode change, back, Tab and the `launcher query` IPC, which is the same two lines in five places with the fifth forgotten. So `DictionaryService.asked` is a property over `IslandService.launcherOpen` and `LauncherService.mode`/`query`, debounced by `Config.dictionaryLookupDelay`. Caching the empty answer is what gives the mode its extra kind of nothing: `undefined` is "not asked yet" and `[]` is "asked, nothing there", so "Looking up “dog”…" is on screen for the quarter second during which "No entry" would be a lie. |
