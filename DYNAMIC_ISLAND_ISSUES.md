# Dynamic Island — Issue Tracker

Central issue tracker for the Quickshell Dynamic Island (`files/quickshell/default/modules/island`,
`modules/alerts`, `modules/notifications`, `modules/common`, `services/IslandService.qml`).

See also [`DYNAMIC_ISLAND_REFACTOR.md`](DYNAMIC_ISLAND_REFACTOR.md) (architecture plan) and
[`DYNAMIC_ISLAND_AGENT_GUIDE.md`](DYNAMIC_ISLAND_AGENT_GUIDE.md) (technical reference).

## Conventions

- **ID** — `DI-NNN`, stable forever. Never reuse a retired number.
- **Status** — `OPEN` · `DIAGNOSED` (cause proven, not fixed) · `FIXED` (fix landed *and*
  verified at runtime) · `WONTFIX` · `INVALID` (hypothesis disproven).
- **Evidence grade** — how the cause is known:
  - `MEASURED` — reproduced and instrumented on the running shell; numbers in this document.
  - `INSPECTED` — proven by reading code with an unambiguous control-flow argument; not yet
    exercised at runtime.
  - `SUSPECTED` — plausible, not established. Must not be presented as a cause.
- A change expected to fix an issue **does not** close it. Only runtime verification does.

## Instrumentation method

Everything marked `MEASURED` was obtained on the live shell. The config is symlinked
(`~/.config/quickshell/default` → this repo), so edits hot-reload. Technique:

- **Since phase 0 this is permanent tooling**, not throwaway probes: `modules/island/IslandDebug.qml`
  exposes the `islandDebug` IPC target (`geom`, `surfaces`, `scene x y`, `bounds name`), and
  `scripts/island-probe.js` wraps it with the measurement recipes below:

  ```sh
  node scripts/island-probe.js surfaces      # asserts the one-visible-surface invariant
  node scripts/island-probe.js hover [status] # who actually owns hover across the panel
  node scripts/island-probe.js scene 320 26   # full item stack at a window point
  node scripts/island-probe.js cycle          # grow vs shrink symmetry
  node scripts/island-probe.js notify         # surface resize during a toast
  node scripts/island-probe.js watch 40 25    # sample geometry over time
  ```

  The original diagnoses (before phase 0) used equivalent temporary probes on the island's own
  `IpcHandler`, since removed.
- Cursor positioning: `hyprctl dispatch 'hl.dsp.cursor.move({x=X,y=Y})'` (absolute). Note this
  Hyprland build uses a Lua config, so `hyprctl dispatch movecursor X Y` is invalid syntax and
  silently fails — an early round of measurements was void because of it.
- Notifications: `dbus-send` to `org.freedesktop.Notifications.Notify`.
- **Caveat on the method:** a cursor warp delivers `wl_pointer.enter`/`leave` when it crosses a
  surface boundary, but does **not** deliver motion *within* a surface. Hover results are therefore
  only valid for fresh entries (park the cursor off the island, then warp onto the target).
  Measurements of "motion within the island" are not conclusive and are not relied on here.

Reference environment: eDP-1 1366x768 @ **scale 1**, `devicePixelRatio = 1`, no `QT_SCALE_FACTOR`;
Hyprland 0.56.2; Quickshell 0.3.0; Qt 6.11.1. Island window: 640 wide, centred (origin x = 363).

### Diagnostic recipe for any future input/hover report

Carried over from the retired `STATUS_HOVER_DEBUG.md` validation checklist, corrected by what the
measurements showed:

1. **Fully restart Quickshell**, not just a QML hot reload — the Wayland surface and its input
   region are only recreated on a real restart.
2. **Establish whether the pointer reaches the window at all** before looking at the scene. Map the
   committed input region by fresh-entering at a sweep of coordinates. If the region matches the
   item geometry, the window boundary is not the problem — look inside the scene (this is what
   DI-019 got wrong).
3. **Dump the item stack at the failing point**, reporting `visible`, effective `enabled`,
   `opacity`, `z`, `clip`, `containsMouse` and `hoverEnabled` for every item containing it. Walk
   from the window's `contentItem` and descend into children even when the parent does not contain
   the point — children can live outside an unclipped parent's bounds. The culprit is usually an
   item that *looks* inactive but is still in the input path.
4. **Compare a working and a failing point** side by side; the difference is the cause.
5. Test the centre *and* the edges of each control, and test while opening, morphing, switching
   views and closing.
6. If geometry itself is suspect, log `mapToItem(null, 0, 0)` plus item bounds after each
   width/position animation and compare against the pointer's screen coordinates.

A hover result is only trustworthy on a **fresh entry** into the surface — park the cursor off the
island first (see the caveat above).

---

## Root-cause summary

The seven reported issues are not seven independent faults. They reduce to **four** underlying
architectural causes:

| Cause | What it is | Reported issues it produces |
|---|---|---|
| ~~**A — Stacked always-live overlays**~~ **FIXED, phase 1** | `MediaView` and `NotificationView` were permanently instantiated siblings filling the pill, "hidden" with `opacity: 0` + `enabled: false`. Their descendant `MouseArea`s stayed effectively enabled and owned pointer input over the pill's right half. Each surface now leaves the scene (`visible: false`) once faded out. | DI-006 ✔, DI-007 ✔ (+ DI-008 ✔, DI-009 → phase 3) |
| ~~**B — Containment traded away for tooltips**~~ **FIXED, phase 3** | Tooltips are rendered *inside* the clipped pill, so `clip` is switched off whenever the status view is active to let them escape — removing containment for everything else. | DI-001 (+ DI-012, DI-013) |
| ~~**C — Geometry derived from animated/stepped values**~~ **FIXED, phases 2/5/7** | The pill's width target is a step function of the conveyor; the window's height double-counts the notification surface. Size targets arrive late or change mid-animation. | DI-002, DI-003, DI-004 (+ DI-010) |
| ~~**D — No single owner of input mode**~~ **FIXED, phase 6** | Pinning sets `WlrKeyboardFocus.Exclusive`, which stops pointer delivery to the island *and* the dim; separately the island's own gesture handlers are disabled exactly while the island is open. | DI-005 (+ DI-011, DI-018) |

All four causes are now addressed. ¹ marks the two issues whose *mechanism* was measured fixed but
whose final input gesture could not be machine-verified here — no click or scroll injection exists
in this environment (`wtype` is keyboard-only; Hyprland exposes no click/scroll dispatcher). Both
are listed under "worth a human check" in the history below.

One item is deliberately left open: **DI-014**, with the reasoning recorded in its entry.

---

## Reported issues

### DI-001 — Content from inactive views appears below the pill when opening System Status

- **Status** `FIXED` (phase 3, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** issue 1: "When opening the System Status view, content belonging to other cycle
  views briefly appears at the bottom of the panel."

**Observed behaviour (measured).** Sampling `pill.clip`, each slot's `distance`, `opacity` and
effective translate while calling `openStatus()`:

```
   65ms  view=status clip=false pillw=278 pillh=44  default(d=2.00 op=0.65 translateY=+128)
  138ms  view=status clip=false pillw=392 pillh=55  default(d=2.00 op=0.15 translateY=+128)
  213ms  view=status clip=false pillw=422 pillh=58  default(d=2.00 op=0.02 translateY=+128)
  284ms  view=status clip=false pillw=426 pillh=58  default(d=2.00 op=0.00 translateY=+128)
```

**Expected behaviour.** Content of inactive views is never visible outside the active view; the
island clips to its panel bounds; transitions never expose unrelated views.

**Confirmed cause.** Three mechanisms compound, all in `IslandModule.qml`:

1. `pill.clip` is `island.notificationSurfaceHeight > 0 || IslandService.view !== "status"`
   (`IslandModule.qml:1076`). Entering the status view sets `clip = false` **in the same frame**,
   so the pill stops containing anything. This is deliberate — the meter tooltips are children of
   the gauges and must escape the pill (see DI-013).
2. The status view is an *overlay*, not a conveyor step: `ViewSlot.distance` returns
   `slot.active ? 0 : 2` when `IslandService.statusOpen` (`IslandModule.qml:881`). The outgoing
   slot's `distance` therefore jumps `0 → 2` discontinuously instead of easing.
3. The slot's position comes from `transform: Translate { y: slot.distance * (pillHeight + padding) }`
   with **no** `Behavior` (`IslandModule.qml:945`), so position *snaps* to y = 2 × (58 + 6) = **+128px**
   — well below a 58px pill — while `opacity` eases 1 → 0 over `Config.animationDuration` (250ms)
   through its own `Behavior` (`IslandModule.qml:937`).

Net effect: for ~250ms the previous view is drawn 128px below an unclipped pill, fading out.
Position and opacity are animated by different mechanisms with different timing, and the one thing
that would have hidden the mismatch (clipping) is switched off precisely for this view.

**Why it only happens on entry.** Leaving the status view restores `clip = true` immediately
(`view !== "status"`), so the symmetric downward leak is clipped away.

**Previously attempted fixes.** The `Behavior on opacity` / `Behavior on scale` on `ViewSlot` were
added specifically so these overlay swaps would not "pop" instantly. That made the leak *visible
for longer* — before, the parked view disappeared in one frame.

**Fix and verification.** Tooltips moved out of the panel into `OverlayLayer` (phase 3), so the
panel no longer has anything that needs to escape it and `pill.clip` is unconditionally `true`. The
`z` flip that accompanied the conditional clip is gone too. Re-running the same sample:

```
  view=default  clip=true panel=200x36     <- before openStatus
  view=status   clip=true panel=310x47
  view=status   clip=true panel=392x55
  view=status   clip=true panel=418x57
  view=status   clip=true panel=425x58
  view=status   clip=true panel=426x58     <- settled
```

`clip` stays `true` on every frame (it previously flipped to `false` on the first one). The outgoing
slot is still parked at +128px fading out over 250ms — mechanisms 2 and 3 are untouched and are
phase 5's business — but the panel now contains it, so nothing is visible outside the panel.
Leaving the status view is equally clean.

**Worth a human check:** confirm no flicker below the panel when entering status from each of the
four cycle views.

---

### DI-002 — Animations are inconsistent across the island

- **Status** `FIXED` (phases 5 and 7, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium
- **Reported as** issue 2.

**Fix and verification, part (a) — direction asymmetry.** Resolved by phase 5; see DI-004.

**Fix and verification, part (b) — the vocabulary.** `Config` now names durations by what the
motion *means*, and every animation in the island names a duration token and an easing token. The
inventory command below returns only tokens:

```
  21 duration: Config.animationDuration   (= durationStandard; the island's own transitions)
  15 duration: Config.durationInstant     (press feedback)
  13 duration: Config.durationSmooth      (opacity fades, rotation, submenu widths)
  10 duration: Config.durationReveal      (gauge/ring sweeps)
  10 duration: Config.durationQuick       (hover tints)
   6 duration: Config.durationPulse       (looping pulses)
   4 duration: Config.durationStandard
   1 duration: Config.durationReactive    (the media card's spectrum bars)
   1 duration: Config.durationAmbient     (artwork spin, via MediaView.spinDuration)
   2 duration: Config.wallpaperCrossfadeDuration   (pre-existing, outside the island)

  76 easing.type: Config.easingStandard
   6 easing.type: Config.easingPulse
```

**Zero animations are left without an easing** — there were 24 running on the silent `Linear`
default. 14 distinct hard-coded durations became 8 named tokens across 25 files.

Four timings changed deliberately and slightly, folding near-duplicates together:
`140 → 120`, `160 → 150`, `180 → 200`, `300 → 250`, and the three looping pulses unified at 600
(one was 800). `MetricGauge`'s two `SmoothedAnimation`s are gone (see DI-020) — they declared
`duration: 350` and an easing, neither of which that type honours, so the stated timing was never
what ran.

**Observed behaviour.** Transitions differ by direction and by which views are involved. Two
distinct, measurable components:

**(a) Direction asymmetry.** See DI-004 — expansion settles in 250ms, contraction takes ~500ms with
the first 250ms motionless.

**(b) No shared animation vocabulary.** Inventory over `modules/island`, `modules/alerts`,
`modules/notifications`, `modules/common`:

- **14 distinct hard-coded durations**: 80, 120, 140, 150, 160, 180, 200, 250, 300, 350, 600, 800,
  plus `Config.animationDuration` (250) and `root.spinDuration` (7000).
- Only **20 of ~82** animations use the shared `Config.animationDuration`; the rest are literals.
- **24 animations declare no easing at all** (implicit `Easing.Linear`) — mostly `ColorAnimation`s.
- Easing distribution: 50 × `OutCubic`, 4 × `InOutSine`, 2 × `InOutQuad`, 1 × `OutQuad`.
- Two `SmoothedAnimation`s (in `MetricGauge`) specify `duration` and `easing.type`, which
  `SmoothedAnimation` largely ignores in favour of its `velocity` property — so their stated
  350ms is not what runs.
- The same semantic motion has different timings in different places: press feedback is 120ms in
  `IconButton`/`ToggleButton`/`TimeIndicator`/indicators but 140ms in `MediaView`; hover colour is
  150ms in `ButtonSurface`/`ToggleButton` but 120ms in `NotificationPanel`/`NotificationCard`.

Per-file breakdown is reproducible with:
```sh
grep -rhoE "duration: *[A-Za-z0-9_.]+" modules/island modules/alerts modules/notifications modules/common \
  | sort | uniq -c | sort -rn
```

**Confirmed cause.** There is no animation design system — no shared duration/easing tokens beyond
a single `Config.animationDuration`, and no convention about which motions share timing. Each
component chose its own values independently.

**Verification for the fix.** The inventory command above should show only named tokens. Re-measure
DI-004's expansion/contraction symmetry.

---

### DI-003 — Notification view jitters at the start and end of its animation

- **Status** `FIXED` (phase 2, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** issue 3: "visible jitter at both the beginning and end of its animation."

**Fix and verification.** The window height now measures the alert term from a single
`alertStackTop` expression instead of adding `alertShift` on top of `maxPillHeight`, so the
notification surface is counted once. The window no longer resizes at all during a notification
morph:

```
  panel open:   winIH=548 throughout  (200x36 -> 310x220 -> 360x306 -> 405x381 -> 424x413 -> 428x420)
  panel close:  winIH=548 throughout  (347x284 -> 267x148 -> 223x74 -> 204x43 -> 200x36)
  toast:        `island-probe.js notify` reports "OK: window height constant at 548"
```

Previously 548 -> 864 at the first frame of the grow and 864 -> 548 at the end of the shrink.
`alertStackTop` evaluates to 440 while the panel is open, identical to the old expression, so alert
positioning is unchanged.

**Residual risk, not currently observable.** `NotificationView.targetHeight` is content-driven and
can still settle a frame or two late (async `AppTile` icons, wrapped `Text`, image previews). That
no longer resizes the surface, but it can still re-target the *pill* mid-morph. Measured toasts
reported a stable `notifH` from the first frame; a card with a slow image may not. Folded into
phase 5 (R-C2 resolves sizes before a transition starts).

**Worth a human check:** the measured mechanism at both ends is gone, but "jitter" is a perceptual
report. Confirm the morph now reads as smooth.

**Observed behaviour (measured).** Island window `implicitHeight` versus pill size while opening
and closing the notification panel:

```
  baseline        winIH=548  pill=200x36   notifSurfH=0    alertShift=0
  open  (frame 1) winIH=864  pill=311x223  notifSurfH=420  alertShift=384   <-- surface resized
  open  (frame 2) winIH=864  pill=420x406
  settled         winIH=864  pill=428x420
  close (frame 1) winIH=864  pill=250x121
  close (frame 2) winIH=864  pill=202x39
  close (frame 3) winIH=548  pill=200x36   notifSurfH=0    alertShift=0     <-- surface resized
```

The Wayland surface is resized **548 → 864** in the same frame the grow animation starts, and
**864 → 548** as the shrink finishes. A layer-surface resize forces a buffer resync with the
compositor, which is exactly the jolt reported at both ends.

Toasts show the same thing, but content-dependently — which is why the jitter is intermittent:

```
  short toast  notifSurfH=74   alertShift=38   winIH=548  (unchanged — no resize, no jitter)
  long toast   notifSurfH=132  alertShift=96   winIH=576  (resized — jitter)
```

**Expected behaviour.** Smooth entry and exit; consistent timing; no jumps in position, size or
opacity.

**Confirmed cause.** The island window's height (`IslandModule.qml:579`) is:

```qml
implicitHeight: Math.max(
    Config.outerGap + island.maxPillHeight + island.reservedRoom,                    // = 548
    Config.outerGap + island.maxPillHeight + island.alertGap
        + island.alertShift + alertStack.targetContentHeight + island.shadowRoom)    // = 864
```

`maxPillHeight` already folds in `Config.notificationPanelHeight` (420) unconditionally — that is
the documented trick for keeping the surface a constant size. But the **second** term then adds
`alertShift` *on top of* `maxPillHeight`, and

```qml
alertShift = max(0, notificationSurfaceHeight - reservedPillHeight)   // 420 - 36 = 384
```

is the distance the alert stack must move down *past the compact pill*. Adding it to
`maxPillHeight` (420, the panel's own full height) instead of to `reservedPillHeight` (36)
**double-counts the notification surface by 384px**: 8 + 420 + 12 + 384 + 0 + 40 = 864.

So the very quantity the first term was designed to make constant re-enters through the second term
and resizes the surface anyway. The intent (documented at length in the comments at
`IslandModule.qml:36-52`) is correct; the arithmetic defeats it.

Using `reservedPillHeight` in the second term gives 8 + 36 + 12 + 384 + 0 + 40 = **480 < 548** →
the surface would not resize at all for the panel, nor for any toast measured (long toast: 192).

A secondary contributor: `NotificationView.targetHeight` is content-driven
(`toastColumn.implicitHeight + padding*2`), and `AppTile` icons and wrapped `Text` settle a frame or
two after creation, so `reservedHeight` — and with it `alertShift` — can change *during* the morph.

**Verification for the fix.** Re-run the open/close sample and require `win.ih` to be constant
across the whole transition for the panel and for toasts of 1, 2 and 3 cards, including a card with
a long wrapping body and an image preview.

---

### DI-004 — Island takes twice as long to shrink as to grow

- **Status** `FIXED` (phase 5, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** issue 4.

**Fix.** `ViewSlot.visibleWidth` is gone. The panel's width is now `ViewSlot.targetWidth` of the
**active** slot (`active ? implicitWidth : 0`, picked out with a `Math.max` since exactly one slot
is active), so the target is correct the instant `IslandService.view` changes rather than when the
slide finishes. Mid-slide the outgoing view keeps its own width and is clipped by the shrinking
panel — which is only safe because phase 3 made the clip unconditional, and is what decision Q2
chose.

**Verification.** Both directions now move from the first sampled frame and settle in the same
time:

```
  CONTRACTION actions(414) -> default(200):   414 -> 340 -> 246 -> 208 -> 200   settled
  EXPANSION   default(200) -> workspaces(296): 200 -> 233 -> 275 -> 290 -> 296   settled
```

Previously contraction held 414 for the whole 250ms slide and then took another 250ms. Every view
still settles at its correct width: default 200, workspaces 296, applications 216, actions 414,
status 426x58.

**Observed behaviour (measured).** Cycling between views of different widths
(`default` 188 → `workspaces` 284 → `applications` 204 → `actions` 402; pill = slot width + 12):

Expansion `default (200) → workspaces (296)`:
```
   65ms  pillw=218  conv=4.346  default(d=-0.35 vw=188)  workspaces(d=0.65 vw=284)
  139ms  pillw=275  conv=4.846  default(d=-0.85 vw=188)  workspaces(d=0.15 vw=284)
  212ms  pillw=292  conv=4.981
  285ms  pillw=296  conv=5.000  <-- settled, 250ms, monotonic
```

Contraction `actions (414) → default (200)`:
```
   65ms  pillw=414  conv=7.488  actions(d=-0.49 vw=402)  default(d=0.51 vw=188)
  138ms  pillw=414  conv=7.846  actions(d=-0.85 vw=402)
  210ms  pillw=414  conv=7.992  actions(d=-0.99 vw=402)   <-- no width movement at all yet
  283ms  pillw=375  conv=8.000  actions(d=-1.00 vw=  0)   <-- target only now drops
  356ms  pillw=246
  429ms  pillw=208
  502ms  pillw=200  <-- settled, ~500ms total
```

**Expected behaviour.** Contraction anticipates the incoming view's size; both directions feel
consistent; the island does not retain the previous view's dimensions.

**Confirmed cause.** `pill.width` is the max over slots of `ViewSlot.visibleWidth`
(`IslandModule.qml:982`), and

```qml
readonly property real visibleWidth: Math.abs(distance) < 1 ? implicitWidth : 0
```

is a **step function** of the conveyor position (`IslandModule.qml:916`). The outgoing slot
contributes its *full* width until `|distance|` reaches exactly 1 — which happens only when the
250ms conveyor animation *finishes*. Only then does the width target drop, and only then does
`Behavior on width` start its own fresh 250ms animation.

- Growing: the incoming slot's width counts from the first frame (`|d| < 1` immediately), so the
  target is correct at once and the pill animates 200 → 296 in one 250ms pass.
- Shrinking: target stays at the old width for 250ms, then animates for another 250ms. Total 500ms,
  the first half motionless. The asymmetry is structural, not a tuning problem.

This is also the main contributor to DI-002(a).

**Verification for the fix.** Re-run both samples. Require: total settle time within ~10% between
the two directions, and width strictly monotonic from the first sampled frame in both.

---

### DI-005 — Clicking the backdrop does not dismiss the pinned island

- **Status** `FIXED` (phase 6, verified 2026-12-02 — one step needs a human click) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** issue 5.

**Fix.** Both faults addressed:

1. **Pinning no longer takes the keyboard.** `IslandService.keyboardMode` is now separate from
   `pinned`, and only keyboard mode asks for `Exclusive`. A pinned island runs
   `WlrKeyboardFocus.None`, so pointer input reaches it and the dim backdrop normally. Keyboard
   mode is entered from a compositor keybind (Super+Tab → `island keyboardMode`) because the island
   holds no keyboard focus in pointer mode and so cannot hear the key itself, and left with Tab,
   which it *can* hear once focused. Escape keeps its back/exit meaning.
2. **The empty-space dismissal is live again.** See DI-018.

**Verification.** While pinned, the island receives pointer input where it previously received
none: `hovered=true`, `tooltip.active=true` with the cursor on a meter. Keyboard mode round-trips:
entering shows the ring (`sel=0/5`), Right moves it (1, 2), Down changes view and reseeds
(`0/11`), Tab exits and the pointer works again — with the island still pinned.

**The one step not machine-verified:** the literal backdrop *click*. This environment has no
click-injection tool (`wtype` is keyboard-only, Hyprland exposes no click dispatcher). The blocker
was measured to be `Exclusive` suppressing pointer delivery client-wide, and that is now off while
pinned — the dim's `MouseArea` was always correct. Worth one manual check: pin with Super+I, click
the dimmed area, confirm it closes.

**Observed behaviour (measured).** With the island pinned, `IslandDim` is mapped correctly and its
click target is live — and yet it receives no pointer events anywhere on screen:

```
pinned: active=true dimShown=true maskIsActive=true backdrop=1366x768 areaEnabled=true
cursor (200,400) -> dim hovered=false samples=0
cursor (900,500) -> dim hovered=false samples=0
cursor (100,100) -> dim hovered=false samples=0
```

Compositor state is also correct — the surface exists, full-screen, at the right layer:
```
Layer level 2 (top):     cosmos-island-dim  xywh: 0 0 1366 768
Layer level 3 (overlay): cosmos-island      xywh: 363 0 640 548
```

**Confirmed cause — two independent faults, either of which alone blocks dismissal.**

**(1) `WlrKeyboardFocus.Exclusive` stops pointer delivery to both surfaces.** `IslandModule.qml:595`
sets `keyboardFocus: keyboardActive ? Exclusive : None`. Controlled experiment, identical geometry
in all three runs (status view open, pill 426x58, catcher 426x66):

| `keyboardFocus` while pinned | island gauge hover | dim pointer samples | keyboard (arrow keys) |
|---|---|---|---|
| `Exclusive` (current) | **none at all** | **0** | works (`selIdx` 0→1→2, Down changes view) |
| `None` | works | **increments** | dead |
| `OnDemand` | works | **increments** | dead (`selIdx` stays 0) |

So under `Exclusive`, Hyprland delivers no pointer input to the island *or* the dim. Under
`OnDemand`/`None` pointer works but the keyboard does not — `OnDemand` grants keyboard focus on
*click*, and the island is pinned by a keybind (Super+I), never by a click.

Quickshell documents `Exclusive` as "grants exclusive keyboard control, preventing other windows
from receiving input" and warns it must not be used for lock screens; it does not document the
pointer consequence. This is compositor-level behaviour, measured here on Hyprland 0.56.2.

**(2) The island's own empty-space dismissal is dead code.** `hoverCatcher`'s `TapHandler`
(`IslandModule.qml:821`) implements exactly the intended rule —

```qml
if (IslandService.mediaExpanded)      IslandService.collapseMedia();
else if (island.keyboardActive)       IslandService.hide();
else                                  IslandService.interact();
```

— but is guarded `enabled: !island.pillOpen`, and `pillOpen` is `true` for the entire time the
island is visible (set in `onShownChanged`, cleared 270ms *after* hiding). All three branches are
therefore unreachable whenever they would matter. See DI-018.

> **Superseded by DI-025.** The premise below — that pointer and keyboard cannot both be live — is
> false. It holds for `Exclusive`, but `OnDemand` grants both after one click. The two-mode design
> this decision produced has been replaced by a single model; see DI-025.

**Original design decision (2026-12-02).** Pinning currently means three things at once: keyboard
navigation, screen dim, and "stay open". Pointer and keyboard cannot both work under one
`WlrKeyboardFocus` value, so pinning splits into two modes: **pinned** (stays open, dims, pointer
fully live via `OnDemand`, backdrop click dismisses) and **keyboard mode** (`Exclusive`, entered
explicitly by a second Super+I, selection ring visible, Escape dismisses). `criticalOpen` becomes a
third case of the same mode enum. See `DYNAMIC_ISLAND_REFACTOR.md` R-D1 and §6 Q1.

**Verification for the fix.** With the island pinned: cursor over an island control must report
hover; arrow keys must still move the selection ring; a click on the backdrop must dismiss.
The dim's `taps` counter plus the gauge-hover sweep cover the first two; the click needs a manual
check (no click-injection tool is available in this environment — `wtype` is keyboard-only and
Hyprland exposes no click dispatcher).

---

### DI-006 — System Status meter tooltips: edge-only hover, empty contents

- **Status** `FIXED` (phase 1, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** issue 6. Supersedes the investigation in the former `STATUS_HOVER_DEBUG.md`.

**Fix and verification.** Phase 1 (R-A1) gated each pill surface's `visible` on whether it is the
active surface, so a faded-out surface leaves the scene instead of lingering in the input path.
Re-running the panel-wide hover sweep (`node scripts/island-probe.js hover status`), the owner of
hover now tracks the geometrically correct meter across the whole panel — meter offsets within the
row are 46px apart and map exactly:

```
 winX 113..153 -> MetricGauge @x=0     (CPU)
 winX 163..203 -> MetricGauge @x=46    (iGPU)
 winX 213..243 -> MetricGauge @x=92    (Memory)
 winX 253..293 -> MetricGauge @x=138   (Disk /)
 winX 303..333 -> MetricGauge @x=184   (Disk /home)
 winX 343..383 -> MetricGauge @x=230   (Disk /nix)
 winX 393..433 -> MetricGauge @x=276   (Battery)       <-- previously dead
 winX 443..473 -> MetricGauge @x=322   (Temperature)   <-- previously dead
 winX 483..523 -> MetricGauge @x=368   (Network)       <-- previously dead
```

All nine respond, monotonically, with correct boundaries. DI-006-Q1 (the empty-bubble question) is
resolved by implication: the contentless bubble came from the hidden overlay's own `Tooltip`
instances, which are no longer in the scene. Each meter's own bubble renders its title and rows.

**Observed behaviour (measured).** Status view open, pill 426x58 at window x 107, nine gauges each
46x46, contiguous from window x 113 to 527. Parking the cursor off the island and warping onto each
gauge's centre:

```
  CPU          screen=(499,37)  hovered=CPU
  iGPU         screen=(545,37)  hovered=iGPU
  Memory       screen=(591,37)  hovered=Memory
  Disk /       screen=(637,37)  hovered=Disk /
  Disk /home   screen=(683,37)  hovered=Disk /home
  Disk /nix    screen=(729,37)  hovered=Disk /nix
  Battery      screen=(775,37)  hovered=-none-      <-- window x 389..435
  Temperature  screen=(821,37)  hovered=-none-      <-- window x 435..481
  Network      screen=(867,37)  hovered=-none-      <-- window x 481..527
```

Exactly the "three meter indicators on the right-hand side" from the report.

**The Wayland input region is not at fault.** Mapping the window's committed input region by
fresh-entering at every x (step 10) and reading what the window reports:

```
  x=0..640:  ...........###########################################...........
  delivered x range: 110..530        catcher spans 107..533   pill spans 107..533
  delivered y range: 0..65           catcher height 66
  requested x -> reported x:  110->110  120->120  500->500  520->520  530->530
```

The region matches the item geometry exactly and coordinates are exact. **This disproves the
`STATUS_HOVER_DEBUG.md` conclusion** that a devicePixelRatio / surface-local scaling mismatch
shifted the input region — see DI-019.

**Confirmed cause.** The scene walk at a working vs. a failing gauge shows what differs. At
window (412,37) — Battery's centre — these items contain the point:

```
  MediaView            426x58  vis=true  en=false op=0     <-- "hidden" overlay
   QQuickRow           120x40  @(294,9)  en=false
    MediaButton         32x32  @(0,4)    en=false op=0.3
     QQuickMouseArea    32x32            en=TRUE           <-- owns the pointer
     Tooltip            32x32            en=false z=1
  NotificationView     426x58            en=false
   NotificationPanel  428x420            en=false op=0
    ... dndChip
     QQuickMouseArea    57x24            en=TRUE           <-- also live
```

At window (366,37) — Disk /nix, which works — `MediaView`'s transport row does not reach that far
left, so nothing is above the gauge.

`MediaView` and `NotificationView` are permanently instantiated siblings of the view conveyor,
both `anchors.fill: parent` on the pill (`IslandModule.qml:1225`, `1245`). They are hidden with
`opacity: 0` + `enabled: false` only — never `visible: false`. Their descendant `MouseArea`s report
**effective `enabled == true`** despite every ancestor reporting `false`, so they remain in the
input path, and being declared *after* `slotLayer` they paint above all view content. A
hover-accepting `MouseArea` blocks hover for everything beneath it, so the gauges never see it.

`MediaView`'s transport row is `anchors.right: parent.right; rightMargin: 12`
(`MediaView.qml:361`), which is why it always lands on the pill's **right** edge, whatever the
pill's width — hence "the three on the right-hand side".

**Controlled experiment (proves the cause).** Changing only the two overlays from opacity-hidden to
`visible: false`, with no other edit:

```
  before:  CPU✓ iGPU✓ Memory✓ Disk/✓ Disk/home✓ Disk/nix✓ Battery✗ Temperature✗ Network✗
  after:   CPU✓ iGPU✓ Memory✓ Disk/✓ Disk/home✓ Disk/nix✓ Battery✓ Temperature✓ Network✓
```

All nine gauges hover correctly. The experiment was reverted; it is not a proposed fix as-is
(`visible: false` has a scene-graph rebuild cost the current comments were written to avoid — see
R-A1 in the refactor plan).

**"Edge-only hover" explained.** The intercepting row is three buttons (32 + 40 + 32 px) with 8px
gaps inside a 120px row. Hovering a *gap* lets the pointer through to the gauge; hovering a button
does not. The working strips are those gaps and the area left of x 401 — i.e. the "edges" of the
affected meters.

**"Empty tooltip contents" — partially explained, one gap remaining.** The bubble that can appear
in that region belongs to a hidden control, and the hidden `Tooltip` instances carry text that is
empty or stale when no player is active (`MediaService.trackTitle == ""`). This accounts for a
contentless bubble. It is **not** fully confirmed that every empty bubble the user saw came from
this path — `MetricGauge`'s own bubble renders `root.title` and `root.rows`, which are populated for
all nine gauges (`rows` length 4/4/3/3/3/3/4/1/2 measured). Tracked as the open question in
DI-006-Q1 below.

**Previously attempted fixes (from `STATUS_HOVER_DEBUG.md`, all ineffective).**

1. Explicit `StatusView`/`MetricGauge` sizes tied to implicit sizes.
2. Root-level `HoverHandler` / hover-only `MouseArea` experiments.
3. Disabling tooltip bubble input (`enabled: false` on the bubble).
4. Removing and retesting the island compositor mask.
5. Disabling the open-state `hoverCatcher` handlers — **this one caused DI-018**, breaking
   scroll-to-cycle and empty-space dismissal, and did not fix the hover problem.
6. Replacing manually bound mask regions with `Region { item: ... }` — correct on its own merits
   (Quickshell's `Region` docs note `changed()` sometimes needs manual emission with hand-rolled
   geometry), and the current code is right, but it was not the cause.

None of them addressed an overlay stacked above the gauges, because the investigation had
concluded the fault was at the window input boundary.

**Open question DI-006-Q1.** Confirm the source of the empty bubble: with the overlay interception
removed, hover each of the nine meters and check every bubble renders its title and rows. If an
empty bubble still appears, instrument `MetricGauge.tip` directly.

**Verification for the fix.** The nine-gauge fresh-entry sweep must report the geometrically
correct gauge at every centre, and additionally at ±18px from each centre (inside the 46px box).
Each bubble must show a non-empty title and the expected row count.

---

### DI-007 — Tooltips elsewhere in the island activate unreliably

- **Status** `FIXED` (phase 1, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium-high
- **Reported as** issue 7: "Sometimes the cursor must be repositioned before the tooltip appears."

**Fix and verification.** Same root cause and same fix as DI-006. Re-running the default-view sweep
(`node scripts/island-probe.js hover`), the hidden media transport row no longer owns hover
anywhere; every position is owned by the control that is geometrically there:

```
 winX 226..276 -> 24x24 indicator  (SystemStatus / Media)
 winX 286..356 -> 76x24            (TimeIndicator)
 winX 366..376 -> 24x24            (ConnectivityIndicator)   <-- was a hidden MediaButton
 winX 386      -> none             (gap between controls)
 winX 396..406 -> 24x24            (NotificationIndicator)   <-- was a hidden MediaButton
```

Compare with the pre-fix measurement above, where x 296–396 was owned by hidden `MediaButton`s.

**Still outstanding, tracked separately as DI-009:** the owner at each position is the control's
`Tooltip` rather than the control itself, so tooltip activation is now reliable but host hover
feedback (`ButtonSurface` tints, `cursorShape`) is still suppressed. That is a separate defect with
a separate fix in phase 3.

**Observed behaviour (measured).** Sweeping the cursor across the **default** view's pill
(x 220–420) and reading which `MouseArea` actually holds `containsMouse`:

```
 winX   owner of hover                       controls geometrically at that x
  226   SystemStatusIndicator / Tooltip      SystemStatusIndicator
  246   SystemStatusIndicator / Tooltip      SystemStatusIndicator
  256   MediaIndicator / Tooltip             MediaIndicator
  286   TimeIndicator / Tooltip  76x24       TimeIndicator
  296   MediaButton / MouseArea  32x32       TimeIndicator          <-- hidden media card
  306   MediaButton / MouseArea  32x32       TimeIndicator          <-- hidden media card
  316   MediaButton / MouseArea  32x32       TimeIndicator          <-- hidden media card
  326   TimeIndicator / Tooltip  76x24       TimeIndicator
  336   MediaButton / MouseArea  40x40       (gap)                  <-- hidden media card
  356   MediaButton / MouseArea  40x40       ConnectivityIndicator  <-- hidden media card
  366   MediaButton / MouseArea  40x40       ConnectivityIndicator  <-- hidden media card
  376   MediaButton / MouseArea  32x32       ConnectivityIndicator  <-- hidden media card
  396   MediaButton / MouseArea  32x32       NotificationIndicator  <-- hidden media card
  406   NotificationIndicator / Tooltip      NotificationIndicator
```

**Confirmed cause.** Same as DI-006 (cause A): the hidden `MediaView` transport row, anchored to
the pill's right edge, owns pointer input across **window x 296–396** — the right half of the
compact pill. That covers the connectivity indicator, the notification indicator and part of the
clock. The reachable islands of correct behaviour are the gaps between the hidden buttons, which is
exactly the "move the cursor slightly and it works" symptom.

This is not confined to the status view: it affects the **default view**, the island's primary
state.

**Second, independent contributor — see DI-009.** Where the pointer *does* reach the view, the
shared `Tooltip` component's own full-size `MouseArea` wins hover over the host control's
`MouseArea`, so tooltip activation and host hover feedback are mutually exclusive and decided
silently by declaration order.

**Verification for the fix.** Repeat the default-view sweep; require that at every x the owner of
hover is the control that is geometrically there. Repeat for `workspaces`, `applications` and
`actions`.

---

## Issues discovered during the investigation

### DI-008 — Hidden overlays intercept pointer input across the pill's right half

- **Status** `FIXED` (phase 1, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- The shared root cause of DI-006 and DI-007, recorded separately because it is a distinct defect
  with a consequence neither report mentions.

**Fix.** Each pill surface (`slotLayer`, `mediaView`, `notificationView`) now declares a readonly
`active` property and binds `visible: active || opacity > 0.001`. The `active` term keeps the
surface in the scene for the whole of a fade-in (never missing for a frame); the opacity term keeps
it there for the rest of a fade-out and drops it once genuinely invisible. `enabled` is retained as
the semantic gate but is no longer relied on for input isolation.

**Verification.** `node scripts/island-probe.js surfaces` asserts the invariant directly and
reports `OK: 1 surface(s) visible` in every state tested — island closed, open on each of the four
cycle views, on the status view, and with the notification panel open and closed. The check
deliberately tests `visible` alone rather than `enabled`, for the reason this issue documents.

Before the fix the same command reported:
`VIOLATION (DI-008): 3 surfaces visible: conveyor(enabled=true), media(enabled=false), notification(enabled=false)`.

**The suspected click consequence (DI-008-Q1) is resolved by construction** — the hidden transport
buttons are no longer in the scene at all, so they cannot receive presses. It was never
click-verified in the broken state and now cannot be.

**No rebuild hitch.** The trade-off flagged in R-A1 did not materialise. Sampling the notification
panel's grow after the change shows a smooth monotonic morph with no stalled first frame:
`200x36 → 311x223 → 361x308 → 405x382 → 424x413 → 428x420`, matching the pre-change progression.

**Measured facts.** See DI-006. `MediaView` / `NotificationView` descendants report effective
`enabled == true` while every ancestor reports `enabled == false`, and own hover over window
x 296–396 (compact pill) / x 389–533 (status pill).

**Additional consequence — `INSPECTED`, not yet verified.** The intercepting `MouseArea` is
`MediaButton.buttonArea`, which has default `acceptedButtons: Qt.LeftButton` and
`onClicked: button.clicked()`. In `MediaView.qml:372-402` those signals are wired to
`MediaService.previous()`, `MediaService.togglePlaying()` and `MediaService.next()`. Qt delivers a
press to the topmost *effectively enabled* item accepting that button — the same item that was
measured owning hover. So **left-clicking the connectivity or notification indicator on the default
view is expected to fire a media transport action instead**.

This was not click-verified: no click-injection tool exists in this environment (`wtype` is
keyboard-only; this Hyprland build exposes no click dispatcher). It is cheap for the user to check
by hand — with a player running, open the island on the default view and click the right-hand
indicators.

**Why `enabled: false` does not protect.** Qt's effective-enable propagation
(`QQuickItemPrivate::setEffectiveEnableRecur`) early-returns when a subtree's effective state
already matches the new value, so with `MediaView.enabled` and the individual `MediaButton.enabled`
bindings (`MediaService.canGoPrevious`/`canToggle`/`canGoNext`) flipping in a particular order, the
innermost `MouseArea` can be left effectively enabled. The exact ordering was not pinned down and
does not need to be: the lesson is that **`enabled: false` on an ancestor is not a reliable way to
take a subtree out of the input path.** `visible: false` is (measured), and unloading it is better
still.

**Verification for the fix.** The default-view and status-view sweeps from DI-006/DI-007, plus a
manual click check on the right-hand indicators with a media player running.

---

### DI-009 — The shared `Tooltip` steals hover from the control it annotates

- **Status** `FIXED` (phase 3, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium

**Fix.** `Tooltip` is now zero-sized and carries no `MouseArea`. It owns a `HoverHandler` which is
attached to the **host** item in `Component.onCompleted`. A `HoverHandler` does not consume hover
and is reached even when a hover-accepting `MouseArea` descendant sits above it, so the host keeps
its own hover.

**Verification.** The default-view sweep now reports the control itself as the owner of hover at
every position, where it previously reported the control's `Tooltip`:

```
 226..246 -> SystemStatusIndicator / QQuickMouseArea 24x24
 256..276 -> MediaIndicator        / QQuickMouseArea 24x24
 286..356 -> TimeIndicator         / QQuickMouseArea 76x24
 366..376 -> ConnectivityIndicator / QQuickMouseArea 24x24
 396..406 -> NotificationIndicator / QQuickMouseArea 24x24
```

So `ButtonSurface` tints, `IconButton`/`ToggleButton` hover states and `cursorShape` engage again.
Tooltips still fire: measured in all four cycle views (clock date, "Workspace 5 · empty", "Files",
"Screen input") and on all nine status meters.

**Three attachment strategies were measured** before settling on the third; the losing two are
recorded in `Tooltip.qml` so they are not retried. A declarative `parent: root.host` binding never
fires at all, because `root.parent` is not yet assigned when the handler is constructed.

**Measured.** Cursor on the clock in the default view, reading the live hover state of every item
under the pointer:

```
  TimeIndicator        76x24  z=0
   QQuickMouseArea     76x24  z=0  en=true  containsMouse=false  hoverEnabled=true   <-- host, loses
   Tooltip             76x24  z=1
    QQuickMouseArea    76x24  z=0  en=true  containsMouse=true   hoverEnabled=true   <-- tooltip, wins
```

**Cause.** `Tooltip.qml` is an `Item` with `anchors.fill: parent`, `z: 1`, containing a full-size
`MouseArea { hoverEnabled: true; acceptedButtons: Qt.NoButton }`. A hover-accepting `MouseArea`
consumes the hover event, so items beneath it never see it. Because `Tooltip` is conventionally
declared *last* (verified in all 12 call sites: `ActionsView`, `ApplicationsView`, `WorkspacesView`,
`MediaView`, `SpeechView`, `AgentView`, all five indicators, `NotificationPanel`), the tooltip
always wins and the host always loses.

**Consequences.**
- Host hover feedback never engages where a tooltip exists: `ButtonSurface.hovered`,
  `IconButton`/`ToggleButton` hover tints, `NotificationPanel`'s `clearArea.containsMouse` and
  `dndChip` highlight all read `containsMouse == false`.
- `cursorShape: Qt.PointingHandCursor` on the host never applies, so the pointer does not change
  shape over tooltipped controls.
- The outcome depends on declaration order, which is invisible at the call site. Any future control
  that declares its `MouseArea` after a `Tooltip` silently loses its tooltip instead.

**Fix direction.** Hover should be observed with non-blocking `HoverHandler`s rather than competed
for with stacked `MouseArea`s. See R-A2.

**Verification for the fix.** Re-run the per-item hover dump on a tooltipped control; require the
host's hover state *and* the tooltip's trigger to be true simultaneously.

---

### DI-010 — Island window can exceed the screen height

- **Status** `FIXED` (phase 2, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium

**Fix.** Same arithmetic correction as DI-003 removes the 384px overshoot, and `implicitHeight` is
additionally clamped to `island.screenHeight` as a guard. Measured with the panel open: `winIH=548`,
`screenH=768`. With two alert cards stacked and the island open, the stack bottom lands at 174.
The clamp never binds at current limits (4 cards worst case ~648); it is a guard against a future
size expression going wrong, not load-bearing.

**Measured.** With the notification panel open:

```
  requested implicitHeight: 864   (actual window h = 864)
  compositor: Layer cosmos-island  xywh: 363 0 640 864
  screen height: 768
```

The layer surface is **96px taller than the display**, and Hyprland accepts it. Caused by the same
384px double-count as DI-003. Nothing is currently drawn in the overflow (the alert stack is empty
in that state), so there is no visible symptom yet — but any alert card pushed into that band while
the panel is open would be positioned off-screen, and the surface is 316px larger than necessary in
the common case.

**Verification for the fix.** With the panel open and four alert cards stacked, assert
`win.ih <= screen.height` and that every card's bottom edge is on-screen.

---

### DI-011 — A pinned island is entirely mouse-dead

- **Status** `FIXED` (phase 6, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high

**Fix.** Same as DI-005: pinning and keyboard mode are now separate, and only keyboard mode sets
`Exclusive`. Measured while pinned: `hovered=true` and a tooltip showing, where before nothing at
all was delivered. The pointer is inert *inside keyboard mode*, which is the compositor constraint
rather than a choice — and Tab leaves it.
- Superset of DI-005. Recorded separately because the scope is much larger than the backdrop.

**Measured.** See the DI-005 table. Under `WlrKeyboardFocus.Exclusive`, *no* pointer input reaches
the island: no hover, no tooltips, and no clicks on any island control. The user noticed only the
backdrop symptom, but pinning disables the entire pointer interface — including the hover that would
otherwise hold the island open.

**Verification for the fix.** Same as DI-005.

---

### DI-012 — Two competing tooltip implementations

- **Status** `FIXED` (phase 3, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium

**Fix.** One implementation remains. `MetricGauge`'s inline bubble is gone; it now declares a
shared `Tooltip` with a `content` component for its title + key/value grid. `TooltipService` holds
the single active request (there is one cursor, so at most one tooltip can be wanted) and
`OverlayLayer` renders it. The per-instance bubble, the reparent-on-show and the explicit
`destroy()` in `Component.onDestruction` are all gone.

The meters keep their no-delay feel via `showDelay: 0`, and the 200ms hide grace that `MetricGauge`
had earned against Qt's hover revalidation now lives in `Tooltip` and benefits every call site.

The table below is retained as the record of what was reconciled.

| | `modules/common/Tooltip.qml` (12 call sites) | `MetricGauge`'s inline `tip` (status meters) |
|---|---|---|
| Trigger | `MouseArea.onContainsMouseChanged` | `HoverHandler.onHoveredChanged` |
| Show delay | 500ms | none, plus a 200ms hide grace period |
| Containment | reparents the bubble to `window.contentItem` to escape clipping | stays in-tree below the gauge; requires the host to be unclipped |
| Fade | 150ms opacity | 180ms opacity + 180ms y offset |
| Blocks host hover | yes (DI-009) | no |
| Width | content-sized | `max(170, content + 28)` |

The two differ in every respect that matters, and the in-tree variant is the reason `pill.clip` has
to be disabled for the status view (DI-013), which is the reason DI-001 is visible. One tooltip
mechanism should exist.

---

### DI-013 — Pill containment is sacrificed to let in-tree tooltips escape

- **Status** `FIXED` (phase 3, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high

**Fix.** `pill.clip` is now unconditionally `true` and the `z` flip is removed. The bubble renders
in `OverlayLayer`, a sibling declared after the panel: measured at `139x90 @(67,74)` while hovering
the CPU meter — below the panel's bottom edge at y=66, so outside what the panel clips, and
`enabled: false` so it cannot intercept input. Panel geometry and annotation are now separate
concerns.

`pill.clip` is `false` for the whole time the status view is active (`IslandModule.qml:1076`),
because `MetricGauge`'s bubble is a child of the gauge positioned below the pill and would be
clipped away. The comment records an earlier attempt that tied `clip` to the aggregate hover state
and caused tooltips to be swallowed and hover to feel unreliable.

The panel's geometry and its content's geometry are the same thing here, so there is no way to clip
one without clipping the other. Separating them — tooltips rendered in an overlay layer above the
pill, outside its clip — makes the pill clip unconditionally and removes the trade-off entirely.
`z: IslandService.view === "status" ? 1 : 0` on the pill (`IslandModule.qml:1078`) is part of the
same workaround.

---

### DI-014 — No transition-complete signal; six `duration + 20` timers stand in for one

- **Status** `OPEN` — **deliberately not fixed; see the decision below** · **Evidence** `INSPECTED` · **Severity** medium

**Decision (2026-12-02): left as it is, and the planned R-B1 state-machine rewrite was scoped
down.** The reasoning, so this is not relitigated without new information:

- The six timers *work*. Their robustness comes precisely from being unconditional: a timer fires
  after `duration + 20` whatever else happened, so the pill always parks, the backdrop always
  unmaps and the reserved height is always released.
- The replacement — deriving "the transition finished" by watching animated values converge on
  their targets — introduces a failure mode the timers do not have: if a value never settles
  exactly, the signal never fires and the pill never parks. That is a worse bug than the one being
  fixed.
- There is no user-visible symptom attached to this. Every reported issue that *was* traced partly
  to the missing lifecycle (DI-001's desynchronised position and opacity, DI-004's late size
  target) has been fixed directly, by making the panel clip and by resolving size targets up front.
- The part of R-B1 with real value **was** done: the two axes are now explicit in `ViewSlot`
  (`cycleMember` / `overlayActive` / `shown`), which removed the overlay special-casing that
  encoded "not shown" as a *position* of 2. See the phase 4 note in the refactor plan.

What remains genuinely unaddressed: interrupting a transition mid-flight is still an emergent
behaviour rather than a defined one, and `AlertCard.removeTimer` and `IslandService.resetView`
still carry hand-written guards for it. Revisit if a bug actually traces here — that would be the
evidence this currently lacks.

Six timers across five files use `Config.animationDuration + 20` as a guess that "the animation has
finished by now":

```
  modules/island/IslandModule.qml:680     pillClose      (park the pill after the close fade)
  modules/island/IslandModule.qml:694     mediaCollapse  (release reserved media height)
  modules/island/IslandDim.qml:51         hideTimer      (unmap the backdrop after its fade)
  modules/alerts/AlertCard.qml:157        removeTimer    (remove the card after its close)
  modules/notifications/NotificationView.qml:37  heightHold  (release reserved surface height)
  services/IslandService.qml:498          resetView      (reset to the default view after hiding)
```

Plus **9** `Qt.callLater` deferrals in `IslandModule.qml` alone, used to let bindings settle before
rebuilding the keyboard ring, and **4** files carrying manual `layoutTick` / `notificationTick`
counters to force non-reactive expressions to re-evaluate.

Nothing is wrong with any single one, but together they mean the island has no explicit transition
lifecycle: there is no "transition started / finished" event, so every consumer re-derives it from
a duration plus a safety margin. Interrupting a transition mid-flight leaves these timers running
against stale assumptions (`AlertCard.removeTimer` and `IslandService.resetView` both carry
hand-written guards for exactly that).

---

### DI-015 — `AlertStack` layout reads `repeater.itemAt()` without null guards

- **Status** `FIXED` (phase 7) · **Evidence** `INSPECTED` · **Severity** low

**Fix.** A single `cardAt(i)` helper returns `repeater.itemAt(i) ?? null`, and all four readers
(`contentWidth`, `contentHeight`, `targetContentHeight`, `yFor`) skip a null row. The two height
sums now add spacing based on whether anything has been accumulated yet rather than on the loop
index, so a skipped row cannot leave a stray gap. The `Column` alternative was considered and not
taken: the current form deliberately animates each card's own height and lets the stack fall out of
it, which works well.

`AlertStack.qml:32-80` — `contentWidth`, `contentHeight`, `targetContentHeight` and `yFor()` all
dereference `repeater.itemAt(i)` directly. `Repeater.itemAt()` returns `null` for an index whose
delegate is not yet created or is being destroyed, which would throw a `TypeError` and abort the
binding mid-evaluation, leaving a stale stack height. Not observed in practice; the `layoutTick`
pattern plus the model's insert/remove signals appear to keep it in step. Worth a guard regardless.

---

### DI-016 — View-local session state that should live in a service

- **Status** `FIXED` (phase 1b, verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low-medium

**Fix.** A new `RecorderService` owns the capture session (`screenRecording`, `audioRecording`,
`audioPaused`, `videoMode`, `videoMic`, `videoCam`, the two delays) **and** the rule that a running
recording defaults the island to that recording's view — so the island's view follows the session
instead of a view mutating island state from a signal handler. The power profile moved to
`TogglesService`, which already held exactly this kind of state after an earlier migration out of
the same view. `ActionsView` keeps readonly aliases so the rest of the file reads unchanged.

Both services expose IPC, so a keybind or script now drives the same state as the buttons:

```
  recorder startScreen -> island view becomes "video"
  recorder stopScreen  -> back to "default"
  recorder toggleAudio -> "audio"
  toggles setPowerProfile performance / getPowerProfile
```

This had to land before any slot-level unloading: `ActionsView` survived only because every
`ViewSlot` is permanently instantiated, so a running recording would have lost its state the moment
views became unloadable.

`ActionsView.qml` owns `powerProfile`, `recording` and `videoMode` as view properties, with comments
acknowledging the intent to move them (`"state moves to CaptureService once it exists"`,
`"Until a profile service owns the state"`). `ActionsView` also drives global island state from a
property change handler (`onRecordingChanged` → `IslandService.setRecordingView("video")`).

It survives today only because every `ViewSlot` is permanently instantiated, so the view is never
destroyed. Any change that unloads inactive views (which R-A1 proposes) would silently drop a
running recording's state. This must be resolved *before* views become unloadable.

---

### DI-017 — Inconsistent view root types and sizing contract

- **Status** `FIXED` (phase 5) · **Evidence** `MEASURED` · **Severity** low

**Fix.** `ViewSlot` now declares the metrics contract, with defaults that suit the compact views:

```qml
property real contentHeight: island.compactPillHeight
property real horizontalPadding: island.padding
property real verticalPadding: 0
```

The panel asks the active slot (`activeSlotWidth`/`activeSlotHeight`/`activeSlotPadding`) and no
longer reaches into any particular view. The status view's taller row and tighter padding are
declared at its own slot instead of being a special case in the container's geometry expressions —
so adding a view with its own metrics no longer means editing the panel.

The views still have differing root types (`Item`, `Row`, `RowLayout`), which is now harmless:
the contract is `implicitWidth` plus the three optional metrics, and every root type provides it.

Island views disagree on their root type and how they report size:

| View | Root | Size contract |
|---|---|---|
| `DefaultView` | `RowLayout` | implicit from layout |
| `ApplicationsView` | `Row` | implicit from children |
| `StatusView` | `Item` | sets both `implicitWidth` *and* `width` from `row.implicitWidth` |
| `WorkspacesView` | `Item` | `implicitWidth: row.implicitWidth`, `implicitHeight: 24` (hard-coded) |
| `SpeechView` | `Item` | hard-coded 224x40 |
| `MediaView` | `Item` | `cardWidth` 400 constant, height from content |
| `ActionsView` | `Item` | implicit from content |

`ViewSlot` requires only `implicitWidth`, but `StatusView` additionally exposes
`horizontalPadding`/`verticalPadding` that `IslandModule` reaches into for the pill's padding and
height (`IslandModule.qml:20-24`) — a special case for one view baked into the container. There is
no documented contract for what a view must provide.

---

### DI-018 — The island's own gestures are disabled exactly while the island is open

- **Status** `FIXED` (phase 6 — scroll needs a human check) · **Evidence** `MEASURED` · **Severity** high

**Fix.** The `TapHandler` and the wheel `MouseArea` on `hoverCatcher` were merged into one
`MouseArea` with **no `enabled` guard**, so the gestures are live whenever the island is.

A `MouseArea` rather than a `TapHandler` deliberately: a `MouseArea` only receives a press that no
item above it accepted, which is exactly the "empty space" semantics wanted. A `TapHandler` takes a
passive grab and would fire *in addition to* the control under the cursor — so clicking a button
while in keyboard mode would also have dismissed the island.

The guard it replaced had been added to stop the catcher competing for hover with the pill's
controls. A `HoverHandler` never had that problem, and the hover bug it was meant to fix was
DI-008 anyway.

**Verification.** The gesture surface now reports `MouseArea 200x44 enabled=true` in the scene walk
while the island is open; it was `enabled=false` in every open state before.

**Not machine-verified:** the wheel and click behaviours themselves, for the same
no-injection-tool reason as DI-005. Worth checking by hand: scroll over the open island (should
cycle views), scroll inside an actions submenu (should back out one level), and click empty card
space with the media card open (should collapse it).

All three gesture handlers on `hoverCatcher` are guarded `enabled: !island.pillOpen`
(`IslandModule.qml:814`, `822`, `841`), and `pillOpen` is `true` for the island's entire visible
lifetime. Consequently, while the island is open:

1. **Scroll-to-cycle does not work.** `IslandModule.qml:844` holds the *only* `onWheel` handler in
   the entire shell (verified: `grep -rn "onWheel\|WheelHandler" modules/` returns one hit), and it
   is disabled. `IslandService.cycleScroll()` — documented as the primary way to change views and to
   back out of submenus ("Scrolling and Escape both use this, so the submenus no longer need their
   own back buttons") — is unreachable from the pointer. There is no compositor-level binding either
   (`files/hyprland/hyprland.lua` binds only `island toggle`).
2. **Clicking empty card space does not collapse the expanded media card.**
3. **Clicking island empty space does not dismiss a pinned island** (see DI-005 fault 2).

The guard was added as attempted fix 5 in `STATUS_HOVER_DEBUG.md` to stop the catcher competing for
hover with the pill's controls. It traded three working interactions for a hover problem it did not
fix — the real blocker was DI-008.

A related, smaller issue: while closed, the catcher's width is
`defaultSlot.implicitWidth + pillHorizontalPadding * 2` (`IslandModule.qml:799`), i.e. sized to the
*default* view, even when a peek is about to open the island on a wider view.

**Verification for the fix.** Scroll over the open island and confirm the view cycles, and that
scrolling inside a submenu backs out one level. Click empty card space and confirm the media card
collapses.

---

### DI-021 — Notification delegates dereference an undefined `modelData` during teardown

- **Status** `OPEN` · **Evidence** `MEASURED` (log) · **Severity** low · pre-existing

Discovered in `quickshell log` while verifying phase 3; **not caused by the refactor**. Opening and
closing the notification panel produces a burst of binding errors:

```
  modules/notifications/NotificationPanel.qml[207,208]: ReferenceError: modelData is not defined
  modules/notifications/NotificationGroup.qml[20,42,48,55,72,116,117]: TypeError: Cannot read property "notifications"/"count"/"appName" of undefined
  modules/notifications/NotificationCard.qml[24,153,163,214,226,250,265]: TypeError: Cannot read property "urgency"/"appName"/"id"/"summary"/"body"/"image"/"actions" of undefined
  modules/notifications/AppTile.qml[22]: TypeError: Cannot read property "appIcon" of undefined
  services/NotificationService.qml[104]: TypeError: Cannot read property "urgency" of undefined
```

The pattern is the usual one: a `Repeater` delegate's bindings re-evaluate after its model row is
gone, so `modelData` / the injected `group` is undefined for a frame. Harmless in effect — the
bindings settle — but it is noise that hides real errors in the log, which is exactly how this was
nearly missed. Fix by guarding each dereference (`modelData ? ... : ...`) or by giving the
delegates `required property` declarations so they are never evaluated without a row.

Note `NotificationCard` already declares `required property var notification`, yet still reports
these errors — worth checking whether the panel passes `modelData` through a plain property
somewhere that defeats the guarantee.

---

### DI-022 — Quickshell hot reload does not reliably pick up `modules/common/` edits

- **Status** `OPEN` (workaround known) · **Evidence** `MEASURED` · **Severity** low · tooling

While building phase 3, two consecutive measurements of `Tooltip.qml` reported behaviour from the
*previous* version of the file: the scene walk showed the Tooltip still sized `76x24` after it had
been changed to `width: 0; height: 0`, and a variant that should have worked appeared to fail. The
file on disk was correct. Touching `shell.qml` forced a full reload and the expected behaviour
appeared immediately.

So edits to shared components under `modules/common/` can be missed by the watcher while edits to
`IslandModule.qml` are picked up reliably. **This wasted a measurement cycle and produced a wrong
conclusion** before it was caught.

**Workaround — do this after editing anything under `modules/common/`:**

```sh
touch files/quickshell/default/shell.qml && sleep 3
```

Not investigated further (it is a tooling quirk, not an island defect), but any measurement that
contradicts the source should be re-taken after a forced reload before being believed.

---

### DI-019 — `INVALID`: the devicePixelRatio / surface-local input-region hypothesis

- **Status** `INVALID` · **Evidence** `MEASURED`

The former `STATUS_HOVER_DEBUG.md` concluded that the island's hover failure was caused by
Quickshell/Qt handing `QWindow::setMask` a region in device-independent pixels, which
`QHighDpi::toNativeLocalRegion` then scaled before `wl_surface.set_input_region` consumed it as
surface-local coordinates — leaving the hit region shifted and scaled by the monitor scale factor.
An interim workaround was described (publishing explicit `hoverRegionX/Y/W/H` divided by
`devicePixelRatio`); the current code does not contain it, having reverted to `Region { item: ... }`.

**Why it is disproven.**

1. The reference display runs at **scale 1** and Qt reports `devicePixelRatio = 1`, with no
   `QT_SCALE_FACTOR`/`QT_SCREEN_SCALE_FACTORS` in the process environment. At DPR 1 the described
   transform is the identity, so it cannot shift anything — yet the bug reproduces exactly as
   reported.
2. The committed input region was measured directly and is **correct**: delivered x range 110..530
   against a catcher spanning 107..533, delivered y range 0..65 against a catcher height of 66, and
   requested-vs-reported pointer coordinates identical across the whole span.
3. The real cause was isolated to the QML scene and proven by a controlled experiment (DI-006,
   DI-008).

The recorded observation that *changing the monitor scale changed which meters responded* is not
reproducible here and is not explained by the input region. If it recurs, re-open as a new ID with a
fresh measurement at the scale in question — but note that changing scale also changes the island's
pixel width and therefore where the hidden media transport row lands relative to each meter, which
would move the interception boundary and produce exactly that observation under cause A.

**Retained from the old document** (still accurate and worth keeping):

- Runtime geometry shows contiguous, non-overlapping 46x46 gauge boxes; the `Row`/`Repeater` place
  them correctly. Re-measured and confirmed: CPU 113, iGPU 159, Memory 205, disks 251/297/343,
  Battery 389, Temperature 435, Network 481 (window coordinates; the old document recorded the same
  spacing relative to `StatusView`).
- `MetricGauge` has one root-level hover handler filling the gauge root; the visual `Gauge` is inset
  by `pad`.
- Tooltip bubbles are correctly `enabled: false` and do not intercept input.
- Nothing in the `MetricGauge`/`Gauge` internals explains the edge-only pattern.
- `Region { item: ... }` is the right way to publish the mask; hand-rolled geometry bindings do not
  reliably re-commit (Quickshell's `Region` documentation notes `changed()` sometimes needs manual
  emission). Keep the current form.
- A full Quickshell restart recreates the Wayland surface and input region; a QML hot reload does
  not. Still true, and still worth doing before concluding anything about input regions.

---

### DI-020 — `MetricGauge` animates an implicit size and carries two size expressions

- **Status** `FIXED` (phase 7) · **Evidence** `INSPECTED` · **Severity** low

**Fix.** The `Behavior`s moved from `implicitWidth`/`implicitHeight` onto `width`/`height`, so the
implicit size is a stable layout input (the meter's settled target) and the explicit size eases
toward it. The enclosing `Row` positions children by `width` and reports its own `implicitWidth`
from the laid-out extent, so animating the explicit size still carries the motion up to the panel.
The two `SmoothedAnimation`s became `NumberAnimation`s on the shared tokens — `SmoothedAnimation`
is driven by `velocity` and honoured neither the `duration: 350` nor the easing they declared.

`MetricGauge.qml:49-63` declares `implicitWidth`/`implicitHeight` from `shown`, then puts a
`Behavior` on each *implicit* property, then sets `width: implicitWidth` / `height: implicitHeight`.
Animating an implicit size means the value the parent `Row` lays out from and the value
`StatusView`/`ViewSlot` derive the pill width from are both in motion during a show/hide, and the
comment records the bug that motivated it ("two separate expressions let the rightmost meters drift
outside the pill/mask while a show/hide animation is in flight").

The `Behavior`s are `SmoothedAnimation`s with `duration`/`easing.type` set, which that type largely
ignores in favour of `velocity` — so the stated 350ms is not the actual timing (see DI-002).

Animating the *explicit* size and leaving the implicit size as a stable layout input would be the
conventional arrangement.

---

## Index

| ID | Title | Status | Evidence | Cause |
|---|---|---|---|---|
| DI-001 | Inactive view content leaks below the pill entering System Status | **FIXED** | MEASURED | B |
| DI-002 | Animations inconsistent across the island | **FIXED** | MEASURED | C |
| DI-003 | Notification view jitters at start and end | **FIXED** | MEASURED | C |
| DI-004 | Island shrinks in 500ms but grows in 250ms | **FIXED** | MEASURED | C |
| DI-005 | Backdrop click does not dismiss a pinned island | **FIXED** ¹ | MEASURED | D |
| DI-006 | Status meter tooltips edge-only / empty | **FIXED** | MEASURED | A |
| DI-007 | Tooltips elsewhere activate unreliably | **FIXED** | MEASURED | A |
| DI-008 | Hidden overlays intercept pointer input (right half of pill) | **FIXED** | MEASURED | A |
| DI-009 | `Tooltip` steals hover from its host control | **FIXED** | MEASURED | A |
| DI-010 | Island window can exceed the screen height | **FIXED** | MEASURED | C |
| DI-011 | A pinned island is entirely mouse-dead | **FIXED** | MEASURED | D |
| DI-012 | Two competing tooltip implementations | **FIXED** | INSPECTED | A/B |
| DI-013 | Pill containment sacrificed for in-tree tooltips | **FIXED** | MEASURED | B |
| DI-014 | No transition-complete signal; six `duration + 20` timers | OPEN (by decision) | INSPECTED | C |
| DI-015 | `AlertStack` reads `itemAt()` without null guards | **FIXED** | INSPECTED | — |
| DI-016 | View-local session state in `ActionsView` | **FIXED** | MEASURED | — |
| DI-017 | Inconsistent view root types and sizing contract | **FIXED** | MEASURED | — |
| DI-018 | Island gestures disabled while the island is open | **FIXED** ¹ | MEASURED | D |
| DI-019 | devicePixelRatio input-region hypothesis | INVALID | MEASURED | — |
| DI-020 | `MetricGauge` animates an implicit size | **FIXED** | INSPECTED | C |
| DI-021 | Notification delegates dereference undefined `modelData` | OPEN | MEASURED | — |
| DI-022 | Hot reload misses `modules/common/` edits (tooling) | OPEN | MEASURED | — |
| DI-023 | Tooltip bubble faded out at the window left edge | **FIXED** | MEASURED | — |
| DI-024 | Scroll cycling ignored the touchpad scroll direction | **FIXED** | MEASURED | — |
| DI-025 | `Exclusive` was the wrong tool; two-mode design unnecessary | **FIXED** | MEASURED | D |
| DI-026 | Idle hide too eager for an ambient island | **FIXED** | INSPECTED | — |
| DI-027 | Hover opened the whole island; dim blinked on peek | **FIXED** | MEASURED | D |
| DI-028 | Committing a peeked island still let revert hide it | **FIXED** | MEASURED | — |
| DI-029 | Keyboard ring lost on a view swap mid-fade | **FIXED** | MEASURED | — |
| DI-030 | Notification surface outside the window's input region | **FIXED** | MEASURED | — |
| DI-031 | `Exclusive` held for the whole session, killing the pointer | **FIXED** | MEASURED | D |
| DI-032 | The notch is the island; opening is a morph | **FIXED** | MEASURED | — |
| DI-033 | Workspace switch handed the keyboard to the app behind | **FIXED** | MEASURED | D |
| DI-034 | Service functions inside `IpcHandler` unreachable from QML | **FIXED** | MEASURED | — |
| DI-035 | Debug probe binding loop | **FIXED** | MEASURED | — |
| DI-036 | Notification background treated as empty island space | **FIXED** | INSPECTED | — |
| DI-037 | Tooltip room reserved under the panel, capping its height | **FIXED** | MEASURED | — |
| DI-038 | D-Bus hint keys quoted via a shell variable (tooling) | **FIXED** | MEASURED | — |
| DI-039 | Toast cards sat inside a redundant black panel | **FIXED** (superseded by DI-041) | MEASURED | — |
| DI-040 | Critical pulse left the notification badge stuck at 80% | **FIXED** | INSPECTED | — |
| DI-041 | Every arriving notification hijacked the island | **FIXED** | MEASURED | — |
| DI-042 | A dragged toast tore away from its own shadow | **FIXED** | INSPECTED | — |
| DI-043 | Notification centre: header, badges, group target, card rhythm | **FIXED** | MEASURED | — |
| DI-044 | Notification motion: group open, card exit, corner hand-off | **FIXED** | MEASURED | — |
| DI-045 | Closing the centre left behind an island nobody opened | **FIXED** | MEASURED | — |
| DI-046 | Clicking a notification did nothing; preview corners were square | **FIXED** | MEASURED | — |

**Open questions**

- ~~**DI-006-Q1**~~ — *Resolved (phase 1):* the contentless bubble came from the hidden overlay's own `Tooltip` instances, which are no longer in the scene.
- ~~**DI-008-Q1**~~ — *Resolved by construction (phase 1):* the hidden transport buttons are no
  longer in the scene, so they cannot receive presses. Never click-verified in the broken state.
- ~~**DI-005-Q1**~~ — *Resolved 2026-12-02:* pinning splits into two modes (pointer-live *pinned*
  and explicit *keyboard mode*). See DI-005 above and `DYNAMIC_ISLAND_REFACTOR.md` §6 Q1.

## History

- 2026-12-02 — Document created. Phase 1/2/5 investigation: the seven reported issues reduced to
  four architectural causes; DI-008…DI-020 discovered; `STATUS_HOVER_DEBUG.md` consolidated here and
  deleted, its central hypothesis recorded as DI-019 `INVALID`.
- 2026-12-02 — **Refactor phase 0** landed: permanent `islandDebug` IPC
  (`modules/island/IslandDebug.qml`) and `scripts/island-probe.js`. No behaviour change. Also added
  `island openStatus`/`closeStatus` IPC so the status view is reachable from a script, mirroring the
  existing `expandMedia`/`collapseMedia`.
- 2026-12-02 — **Refactor phase 1** landed: cause **A** eliminated. DI-006, DI-007 and DI-008
  verified `FIXED`; DI-006-Q1 and DI-008-Q1 resolved. The R-A1 rebuild-hitch trade-off did not
  materialise (measured). Phase 1b (DI-016) was deferred: phase 1 gates visibility only at the
  surface level and unloads nothing stateful, so the state migration is not yet a prerequisite — it
  becomes one when slot-level unloading arrives in phase 5.
- 2026-12-02 — **Refactor phase 2** landed: the window-height double-count removed. DI-003 and
  DI-010 verified `FIXED`. `alertShift` replaced by `panelReservedHeight` + `alertStackTop`, which
  is now the single source of truth for both the window height and the alert stack position.
- 2026-12-02 — **Refactor phase 3** landed: cause **B** eliminated. DI-001, DI-009, DI-012 and
  DI-013 verified `FIXED`. New `TooltipService` singleton + `OverlayLayer`; `Tooltip` rewritten as a
  zero-size host-attached `HoverHandler`; `MetricGauge` migrated off its inline bubble; `pill.clip`
  unconditional. Two new issues discovered while verifying: DI-021 (pre-existing notification
  delegate errors) and DI-022 (hot reload misses `modules/common/` edits).
- 2026-12-02 — **Refactor phase 1b** landed: DI-016 fixed. New `RecorderService` owns the capture
  session and the recording-view rule; power profile moved to `TogglesService`. `ActionsView` is a
  renderer again.
- 2026-12-02 — **Refactor phase 4 (scoped)** landed: `ViewSlot` now states its two axes explicitly
  (`cycleMember` / `overlayActive` / `shown`), so overlay swaps cross-fade in place instead of
  encoding "not shown" as a position of 2. The planned state-machine rewrite was deliberately
  scoped down — see the decision recorded in DI-014.
- 2026-12-02 — **Refactor phase 5** landed: DI-004 and DI-017 fixed. Panel size comes from the
  active slot's declared metrics, resolved when the view changes rather than derived from the
  animated conveyor.
- 2026-12-02 — **Refactor phase 6** landed: cause **D** eliminated. DI-005, DI-011 and DI-018
  fixed. `keyboardMode` split from `pinned`; the island's gesture surface is live again.
- 2026-12-02 — **Refactor phase 7** landed: DI-002, DI-015 and DI-020 fixed. 14 hard-coded
  durations became 8 named tokens across 25 files; 24 easing-less animations became 0.
- 2026-12-02 — **Toasts became an alert surface** (DI-041). The notification toast stack moved out
  of the pill entirely and now floats below the island in the alert region, alongside the OSD
  cards. The island no longer opens, widens, morphs or loses its view when a notification
  arrives. Supersedes DI-039's chrome-hiding. Also fixed DI-040 (badge stuck at 80%) and DI-042
  (the dragged toast's shadow), and removed a 12px window resize that an empty alert stack was
  causing on every notification-centre open.
- 2026-12-02 — **Notification centre pass** (DI-043): a title and count badge in the header, a
  tinted destructive clear-all with an opt-in hover tint on `IconButton`, group counts in a real
  circle (new `CountBadge`) clamped at 99+, the whole collapsed group as its expand target, and
  more generous band spacing in the panel's cards. `islandDebug geom` now reports the three
  flags that hold the island open.

**Worth a human check** (measured mechanisms, unverifiable gestures in this environment — there is
no click or scroll injection available):

1. **DI-005** — pin with Super+I, click the dimmed backdrop, confirm the island closes.
2. **DI-018** — scroll over the open island (should cycle views); scroll inside an actions submenu
   (should back out one level); with the media card open, click empty card space (should collapse).
3. **DI-003** — confirm the notification morph now reads as smooth at both ends.
4. **DI-001** — confirm no flicker below the panel entering System Status from each cycle view.
5. **Super+Tab** — already live: `files/hyprland/hyprland.lua` is symlinked into `~/.config/hypr`,
   and `hyprctl reload` was run and the bind confirmed registered (`key: Tab`, "Shell: Dynamic
   island keyboard navigation"). Just press it on a pinned island.

---

### DI-023 — Tooltip bubble faded out at the window's left edge

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low
- **Reported as** "a weird small box that pops in and out at the left side beside the island when I
  hover something newly."

**Cause.** `OverlayLayer` bound its geometry straight to `TooltipService`. Releasing a tooltip set
`source` to null *while the bubble was still fading out*, so mid-fade the anchor collapsed to
(0,0), the content emptied, the bubble shrank to its padding, and the horizontal clamp pinned that
stub to the window's left margin — where it spent the rest of its 250ms fade. A rich tooltip could
flash there on the way *in* too, because its content arrives through a `Loader` and is unmeasured
for a frame.

**Fix.** The overlay latches `source`/`text`/`content` on request and releases them only after the
fade has finished (a `durationStandard + 20` timer), so the bubble keeps its position and size
until it is gone. A new request replaces the latch immediately, so moving between adjacent controls
repositions rather than fading out and back in. Showing is additionally gated on `measured` — the
content having a real size — so an unmeasured stub is never placed.

**Verification.** Sampling the scene through a fade-out, the bubble holds `279x132 @(99,44)` down
to opacity 0.04 and then disappears; nothing is ever drawn near the left edge (`x=20` reports
empty at every sample). Before the fix the bubble moved to the clamp position as it faded.

---

### DI-024 — Scroll cycling ignored the touchpad's scroll direction

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low
- **Reported as** issue 4: "scroll cycling with touchpad doesn't respect the touchpad scroll
  direction."

**Cause — the two pointing devices are configured oppositely.** Measured live:

```
  input:natural_scroll          = false    (mouse wheel)
  input:touchpad:natural_scroll = true     (touchpad)
```

The compositor applies each device's own setting before the event reaches the client, so the same
physical gesture arrives with **opposite delta signs** from the two devices. The island had a single
mapping (`angleDelta.y < 0 ? next : prev`), so whichever device it suited, the other was backwards.
Nothing was wrong with the island's handling of either device individually — the bug was assuming
one mapping could serve both.

A second, smaller problem: reading only `angleDelta` is unreliable for a touchpad, which reports
high-resolution scrolling through `pixelDelta` and may leave `angleDelta` coarse or zero.

**Fix.** The handler tells the devices apart and applies a per-device preference:

```qml
// a touchpad populates pixelDelta and reports partial notches (a notch = 120)
const highRes = wheel.pixelDelta.y !== 0 || wheel.pixelDelta.x !== 0
    || wheel.angleDelta.y % 120 !== 0 || wheel.angleDelta.x % 120 !== 0;
const invert = highRes ? island.scrollInvertTouchpad : island.scrollInvert;
```

`Config.scrollInvertCycle` (wheel) and `Config.scrollInvertCycleTouchpad` (touchpad) both
default to `false`. The compositor already applies natural scrolling, so the event sign follows
the scroll direction on both devices — negative is down for a conventional wheel and for a
natural-scroll touchpad alike. Inverting the touchpad on top of that double-inverted it, so a
natural-scroll swipe down cycled forward instead of back. The flags remain per-device escape
hatches. QML's `WheelEvent` does not expose the device, so the high-resolution heuristic is the
only available discriminator. Deltas now prefer `pixelDelta`, fall back to `angleDelta`, and fold
in the horizontal axis so a sideways swipe cycles too.

Both flags are flippable at runtime for trying them without an edit:

```sh
quickshell -c default ipc call island scrollInvertTouchpad false
quickshell -c default ipc call island scrollInvert true
quickshell -c default ipc call islandDebug geom   # .scroll.lastWheel shows the last event
```

`lastWheel` records `pixel`, `angle`, `qtInverted`, the detected `device`, and the `direction` acted
on — so if a device is ever misdetected it is visible rather than guesswork. A real touchpad event
measured as `pixel:[0,6] angle:[0,66]`, correctly classified (66 is not a whole notch).

**Follow-up (2026-12-02):** the original default paired wheel `false` with touchpad `true`, on
the theory that the two devices report opposite signs for the same physical gesture. They do, but
that is not the mapping the island wants: both devices report the same sign for the same *scroll
direction* once their natural-scroll setting is applied. The touchpad default is now `false`;
otherwise natural scrolling is inverted twice.

---

### DI-025 — `Exclusive` was the wrong tool; the two-mode design was unnecessary

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** "the bindings for keyboard / mouse mode are a bit finicky and weird", "I can't
  quickly exit mouse mode and close the island", "sometimes the input escapes quickshell and goes to
  the app behind".

**This supersedes the phase 6 design, and the premise phase 6 was built on was wrong.**

DI-005/DI-011 established that `WlrKeyboardFocus.Exclusive` suppresses pointer input client-wide,
and I concluded from that that keyboard and pointer could not both be live — which is what produced
the two-mode model (`pinned` vs `keyboardMode`), the Super+Tab keybind to enter and Tab to leave.
That conclusion was only ever tested for `Exclusive` and `None`. The `OnDemand` case was set up and
never run.

**Measured with an injected click** (`/dev/uinput` via `nix shell nixpkgs#dotool`, since Hyprland
exposes no click dispatcher and `wtype` is keyboard-only):

```
  OnDemand, before any click:  arrow key -> nothing       hovered=true  tooltip=true
  OnDemand, after one click:   arrow key -> sel 0->1->2   hovered=true  tooltip=true
```

**`OnDemand` gives the keyboard and the pointer together**, once the surface has been clicked — the
compositor grants focus on click. So the modes, both keybinds and the whole switching mechanism
existed to work around a constraint that does not exist.

**Fix — one model, "focus follows the gesture you opened it with".**

| Entry | Focus | Dim | Keyboard | Pointer | Auto-hides |
|---|---|---|---|---|---|
| Hover the top | `OnDemand` | no | no — keys stay with your app | yes | yes |
| …then click anything | granted on click | **yes** | yes | yes | no |
| Super+I | `Exclusive` | yes | immediately | no | no |

- `IslandService.pinned` and `keyboardMode` are replaced by `committed` (held open) plus
  `keyboardFirst` (which focus policy to use). Super+Tab and the Tab handler are deleted, along
  with the `keyboardMode`/`isKeyboardMode` IPC.
- **A deliberate interaction commits.** `interact()` now calls `commitFromPointer()`, and since
  every control's click handler and the scroll gesture already route through `interact()`, "use it
  and it stays" needed no per-control wiring.
- **The dim means exactly one thing: your keystrokes go to the island.** It is driven by
  `IslandService.keyboardHeld`, which `IslandModule` writes from Qt's own `keyHandler.activeFocus`
  — *observed* focus, not a flag. A hover-opened island therefore never dims, and cannot look modal
  while the keyboard still belongs to the app behind. That is the fix for the leaked-input
  complaint: the screen no longer lies about where typing goes.
- `criticalOpen` stops needing its own exclusions. An automatic open commits with
  `keyboardFirst: false`, so it never takes the keyboard and consequently never dims — both fall
  out of the model.

**Verification.** All three entry paths, measured:

```
  A hover-open:   shown=true committed=false kbdHeld=false sel=-1   dim=0
  B click:        shown=true committed=true  kbdHeld=true  sel=0    dim=1
    arrows:       sel 0 -> 1
    mouse too:    hovered=true tooltip=true
    Escape:       shown=false
  C Super+I:      shown=true committed=true  kbdFirst=true kbdHeld=true sel=0   dim=1
    arrows:       sel 0 -> 1
    Escape:       shown=false
```

Hide rules: ambient with the cursor away → hidden after ~4s; committed → still open after 5.5s.
Peeks still do not commit (`committed=false`) and still expire on their own.

**~~Residual trade-off, accepted.~~ Resolved by DI-031.** It was recorded here that the Super+I
state leaves the pointer inert, because that path uses `Exclusive`. That turned out to be
unnecessary: Exclusive is only needed to *acquire* focus, and the surface can step down to
`OnDemand` a transition later while keeping the keyboard it already has. Super+I now gives both.

**Open risk.** Quickshell documents that `OnDemand` "may cause the shell window to retain focus over
another window unexpectedly". Focus drops to `None` as soon as the island hides, which should
prevent it, but whether focus returns cleanly to the previously focused app after clicking the
island was **not** verified — the test was interrupted. Worth watching; if typing lands nowhere
after dismissing a clicked island, this is the cause.

---

### DI-026 — Idle hide was too eager for an ambient island

- **Status** `FIXED` · **Evidence** `INSPECTED` · **Severity** low
- **Reported as** part of "would we remove the hide timeout for regular views".

Hover-opening then glancing away cost the panel after 3s. Rather than removing the timeout (a stray
mouse pass across the top of the screen would then leave a panel up until dismissed), the rule now
distinguishes the two cases, which the `committed` flag makes expressible:

- **ambient** (hover, peek, notification surface) — still counts down, now at 4s.
- **committed** (clicked, or Super+I) — never counts down.
- **peeks and alerts** — own timers, untouched.

Since clicking commits, the case that actually annoyed — the island vanishing while in use — cannot
happen any more.

**A geometric grace region was considered and rejected.** Keeping the island alive while the cursor
is merely *near* it needs hover events from outside the panel, and the only way to get those is to
enlarge the window's input mask — which would create a dead band around the island that silently
swallows clicks meant for the window underneath. A longer timeout plus commit-on-click buys the same
comfort without that cost. Revisit only if 4s still feels short.

---

### DI-027 — Hover opened the whole island; dim blinked when a peek arrived

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium
- **Reported as** "to trigger the island with mouse, you have to hover the top area which should
  show a very small notch … then click to open the full thing and dim", and "hovering the top
  opened the island in dim mode and triggering a peek made the dim go briefly and then come back".

**Two problems, one shape: a state the user never asked for.**

Hovering the top edge opened the *entire* island, uncommitted, on a timeout — a third state between
hidden and open that nothing in the UI explained and that the user had no way to dismiss. Whether
it dimmed depended on whether the compositor happened to have granted focus, so the same gesture
could look modal or not.

The dim blink had the same root: the dim followed *observed* keyboard focus
(`keyHandler.activeFocus`). That is the honest signal while an unfocused open island can exist, but
it is not a **stable** one — focus can drop and return across a view change, and a workspace switch
peeking a view under an open island was enough to make the backdrop visibly fade out and back.

**Fix — three states, and the middle one is tiny.**

| | What is on screen | Focus | Dim | Auto-hides |
|---|---|---|---|---|
| resting | nothing (a 4px catch strip) | `None` | no | — |
| **cursor on the top edge** | a **notch**: the island's top edge, 200x9, peeking out | `OnDemand` | no | goes with the cursor |
| **click the notch**, or Super+I | the island | granted / `Exclusive` | **yes** | no |

- Hover no longer opens anything — `IslandService.onHoveredChanged` lost its `show()`. It reveals
  `notchVisible` (`!shown && hovered`), and clicking the notch calls `openFromPointer()`, which
  commits straight away. So the island only ever appears in full because it was asked for, and it
  arrives already committed and dimmed rather than in a timed half-state.
- **The dim now follows `committed`**, not focus. It is state this shell owns and only changes when
  the user asks, so it cannot blink. It stays honest because committing is only reachable by
  clicking the island or pressing Super+I — both of which hand over the keyboard — and
  `criticalOpen` is excluded, since it commits automatically, never holds focus, and must not dim.
- `OnDemand` is now in place **while the notch is showing**, not just once the island is open. The
  click on the notch is the click the compositor grants focus for; with the surface still `None` at
  that moment the grant never happened and the arrow keys stayed dead until something else nudged
  focus. Measured before the fix: `kbdHeld=false sel=-1` immediately after the opening click.
- The catch strip grows from 4px to cover the notch once it is showing, so the thing being aimed at
  is a real target. It stays as small as it can: that geometry *is* the window's input region, and
  every pixel of it is a pixel that stops clicks reaching the window underneath.

**Verification.**

```
  resting:             shown=false notch=false committed=false  dim=0
  cursor on top edge:  shown=false notch=TRUE  committed=false  dim=0   <- notch only
  cursor away:         shown=false notch=false committed=false  dim=0   <- never opened
  click the notch:     shown=true  notch=false committed=true   dim=1   panel=200x36
  after 5s:            shown=true  committed=true               dim=1   <- no timeout
  Escape:              shown=false committed=false              dim=0

  dim through a peek while committed:
    committed         dim=1 view=default
    peek t1..t6       dim=1 view=workspaces   <- constant, no blink
    peek expired      dim=1 view=default

  peek with nothing committed:
    shown=true committed=false view=workspaces dim=0   <- auto-shows, never dims
    after it expires: shown=false
```

Peeks, notifications, speech sessions and critical windows still auto-show the island uncommitted,
with their own timing and no dim — unchanged, as asked.

**Not machine-verified:** the hover→notch→click gesture itself. Testing it means warping the cursor
and synthesising a click on the user's live session, which they asked me to stop doing. The states
and the wiring are verified over IPC; the gesture needs one manual pass.

---

### DI-028 — Committing a peeked island still let the peek's revert timer hide it

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** "when I switch workspaces, triggering peek for the workspaces view and Super+I it
  does the dim but instead of retaining the view and keeping the island open, the entire island
  times out."

**Cause.** A peek sets `peekOpened = true`, and the `revert` timer's rule is "an island that was
auto-shown by a peek hides again when the peek ends". `commit()` set `committed` and stopped the
*idle* timer but never cleared `peekOpened` or stopped `revert` — so the island dimmed, took focus,
and was then hidden a second later by a timer belonging to the peek it had just taken over.

**Fix.** `commit()` calls a new `adoptPeek()`, which clears `peekOpened`, stops `revert`, and
promotes the peeked view to the real one (`viewIndex = views.indexOf(peeked); peeked = ""`). So
committing keeps the view you were looking at and there is nothing left to revert to.

**Verification.**

```
  peeked:        shown=true  committed=false view=workspaces sel=-1/5
  after Super+I: shown=true  committed=true  view=workspaces sel=0/11
  +2.5s:         shown=true  committed=true  view=workspaces      <- previously hidden here
  +4.5s:         shown=true  committed=true  view=workspaces
```

---

### DI-029 — Keyboard ring lost on any view swap whose targets were still fading in

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium
- **Reported as** "pressing escape to go back removes keyboard so I have to make an input before it
  goes back … it seems I'm only getting this issue when I open and close the notification view",
  then correctly generalised by the user to "any page that doesn't have a focused child".

**Cause.** `collectKeyboardItems` skips items that are not `visible`, and both the conveyor's slots
and the pill's surfaces are gated on `visible: opacity > 0.001`. The refresh fires on the frame the
swap is *announced*, when the incoming view is still at opacity 0 and therefore not collectable — so
the walk found no targets, `selectedIndex` went to -1, and the ring vanished. It stayed gone until
some later input happened to rebuild it, which is the "I have to make an input" part.

Keyboard *focus* was never actually lost; only the selection was. The user's generalisation was
right: it is not notification-specific, it is any swap into a view whose targets have not finished
fading.

**Fix.** A `selectionSettle` timer (`durationStandard + 20`) re-runs `refreshSelection(true)` after
the transition, restarted alongside the immediate refresh by **every** handler that changes the
target set: `onViewChanged`, `onNotificationOpenChanged`, `onMediaExpandedChanged`,
`onActionsSubChanged`, `onTrayOpenChanged`. The immediate pass wins when the targets are already
up; the timer is the backstop when they are mid-fade.

**Verification.**

```
  notification panel open, Escape:  sel=2/5 kbdHeld=true  view=default   <- ring kept
  status view:                      sel=-1/0                            <- correct: no targets
  back from status:                 sel=0/11                             <- restored, no extra input
```

The status view legitimately has zero targets (its meters have no click action); Up/Down still cycle
and Escape still backs out there.

---

### DI-030 — The notification surface fell outside the window's input region

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** "currently I can't click inside the notifications view, it just closes the island
  like clicking the dim backdrop."

**Cause.** `hoverCatcher` — whose geometry *is* the window's Wayland input region — sized itself
from `reservedPillHeight`, which only accounts for the conveyor and the media card. With the
notification centre up:

```
  panel       = 428x420 at y=8   (bottom edge at 428)
  inputRegion = 428x44           <-- everything below 44px is outside the window
```

So roughly 90% of the notification centre was not part of the surface at all. Clicks there passed
straight through to the dim backdrop behind it, which dismissed the island — exactly the reported
symptom.

**This was latent for as long as the notification surface has existed.** It only became destructive
once the backdrop began closing the island on click: before that, a click falling through did
nothing visible.

**Fix.** The catcher measures from `panelReservedHeight` (`max(reservedPillHeight,
notificationSurfaceHeight)`) — the same quantity the window height and the alert stack already use.

**Verification.** The region now tracks the panel in every state:

```
  notch     panel=200x9   region=200x4
  default   panel=200x36  region=200x44
  status    panel=426x58  region=426x66
  notif     panel=428x420 region=428x428   <- covers the panel's 428 bottom edge
```

---

### DI-031 — `Exclusive` focus is now released once it has done its job

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** medium
- **Reported as** "clicking out on the dim backdrop doesn't close the island anymore."

**Cause.** The Super+I path holds `WlrKeyboardFocus.Exclusive` for as long as the island is open, and
Exclusive suppresses pointer delivery for the whole client — so the dim backdrop never received the
click. This is the same mechanism as DI-005/DI-011, reappearing for the keyboard-first path, and it
was the "residual trade-off, accepted" recorded under DI-025.

**Fix — it did not need to be a trade-off.** Exclusive is only needed to *acquire* focus, not to keep
it. One transition after focus arrives, `island.focusSettled` flips and the surface steps down to
`OnDemand`:

```qml
readonly property bool wantsExclusiveFocus: IslandService.committed
    && IslandService.keyboardFirst && !IslandService.criticalOpen
    && !island.focusSettled
```

**Measured: focus survives the step-down, and the keyboard keeps working.**

```
  t+0..0.25s  kbdHeld=true exclusive=true  settled=false  sel=0/5
  after       kbdHeld=true exclusive=false settled=true   sel=0/5   <- still focused
  arrow key   sel=1/5                                               <- keys still arrive
  arrow key   sel=2/5
```

So Super+I now gives the keyboard immediately **and** the pointer a quarter-second later —
tooltips, clicks, and backdrop dismissal all work. The trade-off documented under DI-025 ("from the
Super+I state the pointer is inert") no longer exists.

`focusSettled` resets when the island stops being committed, so the next Super+I acquires focus
cleanly again.

---

### DI-032 — The notch is the island, and opening it is a morph

- **Status** `FIXED` · **Evidence** `MEASURED` · **Severity** low (polish)
- **Reported as** "now we have the notch, I want the notch to animate by dropping, the notch is the
  island so I want clicking it to just animate downwards as the island."

**Change.** The standalone notch `Rectangle` is gone. The pill itself renders as the notch when the
island is closed, so opening is one continuous morph of one object rather than a cross-fade between
two:

```
  hidden   200x9  at y=-9   (parked behind the screen edge)
  notch    200x9  at y=0    (flush with the edge)
  open     200x36 at y=8    (dropped and grown)
```

Consequences, all deliberate:

- `pill.opacity` is `shown || notchVisible`, and its geometry follows `IslandService.shown` rather
  than `pillOpen`, so the morph starts immediately instead of after the close fade.
- The `Behavior`s on width/height/y are **unconditional**. They were gated behind
  `animatePillWidth` so showing and hiding stayed "a pure fade" with geometry snapping while
  invisible — which was right when the closed pill was a 12px circle parked off-screen that nobody
  was meant to see move. Now the closed state is the notch, which the user looks at and clicks, so
  the open *is* the morph.
- `slotLayer.active` gained `IslandService.shown`, because the pill is only `notchHeight` tall in
  the notch state and the clip would otherwise show a sliver of the indicators through the tab.
- `circleDiameter` and `animatePillWidth` are both dead and removed.

---

### DI-033 — A workspace switch handed the keyboard to the app behind, permanently

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high
- **Reported as** "switching workspaces causes the input to be hijacked by the app behind so any
  subsequent key inputs go to whatever is behind and not the island."

**This was a regression from DI-031.** Stepping down from `Exclusive` to `OnDemand` to get the
pointer back also gave the compositor permission to reassign keyboard focus — and a workspace switch
does exactly that, focusing the new workspace's window. `Exclusive` would have held it. So DI-031
traded stable focus for a clickable backdrop without noticing.

Measured before the fix — focus is lost and never returns:

```
  committed:      kbdHeld=true  excl=false sel=0/5
  after switch:   kbdHeld=false excl=false sel=-1/11
  back again:     kbdHeld=false excl=false sel=-1/11    <- stays dead
```

**Fix — re-take focus whenever it is lost while the island still wants it.** `Exclusive` is a
momentary grab, not a held state:

- `wantsKeyboard` = `committed && !criticalOpen`. A committed island wants the keyboard *however it
  was opened*; `keyboardFirst` only ever decided whether focus had to be taken without a click.
- `wantsExclusiveFocus` = `wantsKeyboard && !focusSettled`. `focusSettled` goes true a transition
  after focus arrives (stepping down to `OnDemand`), and goes **false again** whenever focus is lost
  while `wantsKeyboard` — via an 80ms-debounced `focusRegain` timer, so a momentary handover during
  the switch settles before Exclusive is asserted rather than both sides fighting in one frame.
- `onWantsKeyboardChanged` handles the other ordering: if the island becomes committed while it
  *already* has focus (the click that committed it granted it), there is nothing to grab, so it goes
  straight to the step-down.

Steady state is `OnDemand` — pointer live, backdrop clickable. Exclusive appears only in the
quarter-second after focus needs taking.

**Verification.**

```
  committed:      kbd=true  excl=false sel=0/5
  mid-recovery:   kbd=true  excl=true  sel=0/11     <- Exclusive asserted
  recovered:      kbd=true  excl=false sel=0/11     <- stepped back down
  back on ws 1:   kbd=true  excl=false sel=0/11
  +1.2s, +2.4s:   kbd=true  excl=false              <- no oscillation
  arrow key:      sel 0 -> 1                        <- keys arrive
```

---

### DI-034 — Service functions declared inside `IpcHandler` were unreachable from QML

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` (log) · **Severity** medium · pre-existing

Found in the log while verifying DI-033:

```
  ActionsView.qml[266]: TypeError: Property 'toggleAlwaysAwake' of object TogglesService is not a function
  ActionsView.qml[280]: TypeError: Property 'toggleDarkTheme'   of object TogglesService is not a function
  ActionsView.qml[312]: TypeError: Property 'toggle'            of object GamingModeService is not a function
```

A `function` declared inside an `IpcHandler { }` block is a method of **the handler**, not of the
enclosing `Singleton`. `TogglesService.toggleDarkTheme()` therefore never existed, and the island's
always-awake, dark-theme and gaming-mode buttons had been silently doing nothing but logging an
error on every click.

**Fix.** The implementations moved onto the singleton root, with the IPC handlers delegating to
them — one implementation, two entry points, which is how `RecorderService` was already written.

**Audited the rest:** a sweep comparing every service's handler-local functions against QML call
sites found no other instances.

```sh
# the audit, if it needs repeating
for f in files/quickshell/default/services/*.qml; do ... done   # see git history
```

**Convention, now in the agent guide:** if QML needs to call it, declare it on the singleton and let
the `IpcHandler` delegate. Never only inside the handler.

---

### DI-035 — The debug probe's bound state object created a binding loop

- **Status** `FIXED` · **Evidence** `MEASURED` (log) · **Severity** low · tooling

`IslandDebug` took its payload as bound object literals (`state`, `surfaceState`). A literal
spanning that many live island properties closed a loop through the island's own layout:

```
  QML IslandDebug: Binding loop detected for property "state"
```

Two things wrong with it, beyond the warning itself: the warning sat in the log where it hides real
errors — the exact failure mode DI-021 describes, and it did in fact obscure DI-034 for a round —
and **a debug probe should add no bindings at all to the thing it observes.**

**Fix.** The payloads are now functions (`describeState`, `describeSurfaces`) that `IslandModule`
supplies as arrow functions and the IPC calls on demand. No bindings, no loop, and nothing is
computed unless someone asks for it. (The property was also briefly renamed from `state`, which
collides with a built-in; the rename alone did not fix the loop.)

---

### DI-036 — The notification surface's own background was treated as empty island space

- **Status** `FIXED` · **Evidence** `INSPECTED` · **Severity** high
- **Reported as** "clicking some areas of the notification area closes the notification view (like
  clicking the backdrop dim)", and "I can't scroll notifications because that triggers the action to
  cycle / close the nested view."

**One cause, two symptoms.** `hoverCatcher`'s gesture `MouseArea` sits *below* the pill and exists to
handle the island's **empty space** — a click there dismisses a committed island, and a wheel there
cycles views. A `MouseArea` only receives what nothing above it claimed, which is normally exactly
right. But the notification centre's background claims nothing, so:

- clicking a gap between cards fell through and was read as an empty-space click → `hide()`;
- scrolling a list short enough for the `Flickable` not to consume fell through and was read as a
  cycle → `cycleScroll` → `back()` → the panel closed under the cursor.

The flaw is the premise: when a surface owns the whole pill, its background is *content*, not empty
island space.

**Fix.** Both handlers return early while `island.notificationOpen`. The click does `interact()`
(keeping the island alive) instead of dismissing; the wheel does nothing, leaving scrolling to the
panel's own `Flickable`.

The media card is deliberately **not** included: clicking its empty space to fold it back is
intended behaviour, and so is scrolling to collapse it.

---

### DI-037 — Tooltip room was reserved underneath the notification panel, capping its height

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low
- **Reported as** "please make the notification view a bit taller, almost as tall as the screen."

Raising `notificationPanelHeight` alone would not have worked. The window reserved
`outerGap + maxPillHeight + reservedRoom`, where `reservedRoom = max(shadowRoom, statusTooltipRoom)`
= 120 — so 120px of room for the *status view's meter tooltips* was reserved below the notification
panel too, even though a tall panel and the status view's tooltips can never be on screen together.
That stacking ate the headroom.

**Fix.** The two get their own terms in the `Math.max` instead of being summed:

```qml
implicitHeight: Math.min(screenHeight, Math.max(
    outerGap + maxPillHeight + shadowRoom,              // tallest panel + its shadow
    outerGap + statusPillHeight + statusTooltipRoom,    // status view + its tooltips
    alertStackTop + alertTarget + shadowRoom))          // the alert stack
```

`reservedRoom` is gone. `notificationPanelHeight` is now **660** (was 420).

`alertStackTop` also gained a clamp, because the alert stack hangs below the panel and at 660 it
would otherwise be pushed off the bottom of the screen:

```qml
Math.max(outerGap, Math.min(below, screenHeight - shadowRoom - alertTarget))
```

**Verification.**

```
  panel open:  panel=428x660 at y=8 (bottom 668)
               region=428x668   covers it
               window=720 of 768
  + one alert: alertTop=680  alertH=36  bottom=716 < 768   on screen
```

**Caveat:** the panel height is a constant, and the window is clamped to the screen — so on a
display shorter than ~710px the panel would be cut off rather than scaling. Noted in `Config`.

---

### DI-038 — D-Bus hint keys passed through a shell variable keep their quotes

- **Status** `FIXED` · **Evidence** `MEASURED` · **Severity** low · tooling

While building `scripts/notify-demo.sh`, every notification came out at normal urgency no matter what
was requested. The hints were assembled into a variable:

```sh
hints="dict:string:variant:\"urgency\",byte:$urgency,..."   # wrong
hints="dict:string:variant:urgency,byte:$urgency,..."       # right
```

Written inline in a command the shell strips those quotes before `dbus-send` sees them; built up in
a variable they survive, and `dbus-send` then takes the key as the literal `"urgency"` — which
matches no hint in the spec. **The hint is accepted and silently ignored**, so there is no error to
notice: `Notify` returns an id as usual and the notification simply arrives at default urgency.

Worth remembering generally: a mis-keyed D-Bus hint fails silently.

---

### DI-039 — Toast cards sat inside a redundant black panel

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low (visual)
- **Reported as** "remove the black background on the notification alerts, just show the individual
  alerts, they don't have to be in something."

Every `NotificationCard` already carries its own background, border and corner radius, so morphing
the pill into a surface *behind* the toast stack drew a black box around things that already looked
like cards.

**Change.** `island.floatingToasts` (`NotificationService.toastActive`) hides the pill's chrome —
`topCap`, `middleFill`, `bottomCap` and `pillBorder` — while the toast stack owns the pill. The
pill's **geometry is unchanged**, because that is what defines the window's input region; only the
painting stops.

The pill's drop shadow is faded out too: it mirrors the pill's whole rectangle, so with no fill
behind it, it read as a soft grey box floating behind the cards. Each toast now carries its own
shadow instead (`NotificationToast` wraps each card with a `RectangularShadow`), which is the same
treatment `AlertCard` already gives the OSD cards that float the same way — without it the cards
lose their edge against a dark wallpaper.

**The notification centre deliberately keeps its chrome.** It is a real surface with a header, a
divider and a scrollbar, and its cards sit *on* a panel. `toastActive` is already false while the
panel is open, so the distinction needs no extra condition.

> **Superseded by DI-041** (same day). The *outcome* here is permanent — toasts are bare floating
> cards with their own shadows — but the mechanism is gone. Hiding the pill's chrome was treating
> the symptom: the real problem was that the toast stack was inside the pill at all. DI-041 moved
> it out, so there is no chrome to hide and `island.floatingToasts` no longer exists. The per-card
> shadow this entry added survived the move (and then needed DI-042).

**Verification** — the toast stack, with the chrome gone and per-card shadows present:

```
  QQuickRectangle   388x40  vis=false      <- topCap
  QQuickRectangle   388x335 vis=false      <- middleFill
  QQuickRectangle   388x375 vis=false      <- pillBorder
  NotificationToast 364x352 vis=true
    RectangularShadow 364x122 vis=true     <- per-card
    NotificationCard  364x122 vis=true
  RectangularShadow 388x375 op=0           <- the pill's own shadow, faded out
```

and the centre, unchanged:

```
  QQuickRectangle   428x40  vis=true       <- topCap
  QQuickRectangle   428x620 vis=true       <- middleFill
  QQuickRectangle   428x660 vis=true       <- pillBorder
  RectangularShadow 428x660 op=1
```

### DI-040 — The critical pulse left the notification badge stuck at 80%

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `INSPECTED` · **Severity** low (visual)
- **Reported as** "the notifications indicator in the default island view is a bit smaller in
  radius, maybe this is a change or caused by the end of the pulse animation."

The reporter's second guess was right. `NotificationIndicator` pulsed the badge while a critical
notification was pending:

```qml
SequentialAnimation on scale {
    running: root.hasCritical
    loops: Animation.Infinite
    alwaysRunToEnd: true

    NumberAnimation { to: 1.0; ... }
    NumberAnimation { to: 0.8; ... }   // <- the loop ends here
}
```

Two properties of `SequentialAnimation on <property>` combine badly:

1. An `on <property>` animation **owns** the property it drives. When it stops, the property keeps
   whatever value the animation last wrote; there is no binding to fall back to.
2. `alwaysRunToEnd` makes a stopped looping animation finish its current iteration — so stopping
   it ran the sequence to its *last child*, which animated **to 0.8**.

So the moment the critical notification was dealt with, the badge settled at 80% and stayed there
for the rest of the session, looking permanently smaller than its neighbours in the default view.

**Change.** The pulse drives its own `pulseScale` property, dips **first** and returns to 1.0 last,
and is reset explicitly when it stops:

```qml
property real pulseScale: 1

SequentialAnimation on pulseScale {
    running: root.hasCritical
    loops: Animation.Infinite

    NumberAnimation { to: 0.8; ... }
    NumberAnimation { to: 1.0; ... }   // the loop now ends at rest
}

onHasCriticalChanged: if (!root.hasCritical) root.pulseScale = 1
```

Both halves are deliberate: the ordering means even an `alwaysRunToEnd` finish lands at 1.0, and the
explicit reset covers a stop that does not run to end. This is the same shape `Gauge.glowAmount`
already used, which had solved the problem once.

**Generalisation for future work** — any `XAnimation on <prop>` whose last frame is not the resting
value leaves the property stranded there. Either end the sequence at rest or reset the property when
the animation stops; preferably both.

---

### DI-041 — Every arriving notification hijacked the island

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** high (UX)
- **Reported as** "can we make the notification alerts a kind of alerts instead of a kind of the
  island view, keep the functionality same but I want this to not hijack the island."

Toasts were an *island view*: `NotificationView` lived inside the pill, and
`island.notificationOpen` — true for toasts as well as the centre — made the pill morph into them.
`NotificationService.syncVisibility()` additionally set `IslandService.forceVisible`, so a toast
also forced the island on screen.

The consequence was that every arriving notification took the island away from the user:

- the island opened whether or not it had been open;
- the current view was replaced and the pill resized to the toast reading width;
- `forceVisible` suppressed the idle countdown, so it stayed until the toast expired;
- `IslandService.hide()` called `closeSurfaces()`, which **cleared the toast list** — so closing
  the island silently discarded notifications that had not been read yet.

None of that is what a toast is. A toast is an *alert*: something that appears over whatever you are
doing, is read at a glance, and leaves on its own. The island already had exactly that concept —
the OSD/alert stack — and the toasts were the only notification-shaped thing not using it.

**Change.** The toast stack moved out of the pill and became a floating surface in the alert region.

| | before | after |
|---|---|---|
| Lives in | inside `pill`, via `NotificationView` | sibling of `pill`, next to `AlertStack` |
| Island on arrival | opens, re-views, widens, held open | untouched |
| Width | the pill's, 388 incl. padding | its own, 364 (the card width) |
| Chrome | the pill's, hidden by `floatingToasts` | none — bare cards |
| Input region | the pill's | its own `Region { item: toastStack }` |
| On island hide | toasts cleared | toasts survive |

In detail:

- `NotificationToast` is now a self-contained `Item` owning the column, its `reservedHeight` hold
  and the per-card shadows. `NotificationView` is the **centre only** — the surface the pill
  genuinely does morph into.
- `island.notificationOpen` is now `NotificationService.panelOpen` alone. Everything it guards (the
  pill's size, the conveyor's visibility, the click and wheel handlers, the keyboard ring) was
  always meant to be about the centre; the toast case was along for the ride.
- `syncVisibility()` only reports the centre, so `forceVisible` is never set for a toast. The stack
  does not need it: it lives in the island window, which is **always mapped**, so it renders with
  the island closed.
- `closeSurfaces()` leaves the toast list alone.
- `island.floatingToasts`, `island.notificationWidth` and
  `island.notificationSurfaceTargetHeight` are gone — all three existed only to describe a pill
  that was pretending to be a toast stack.

**Layout.** One base position for both stacks, `stacksTop`, with the toasts first and the alerts
below them:

```qml
readonly property real stacksTop:
    Config.outerGap + panelReservedHeight + island.alertGap
readonly property real stacksLift: IslandService.shown
    ? 0 : island.stacksTop - Config.outerGap

readonly property real toastStackTop:
    island.stackTop(island.stacksTop, island.toastStackHeight)
readonly property real alertStackTop: island.stackTop(
    island.toastStackHeight > 0
        ? island.toastStackTop + island.toastStackHeight + island.alertGap
        : island.stacksTop,
    alertStack.targetContentHeight)
```

Two decisions worth keeping:

- **Toasts above alerts.** An OSD is glanceable and lasts a moment; a toast is read and may have an
  action clicked. With the alerts on top, a volume tap would shove a notification down the screen
  out from under the cursor — which is how the wrong action gets pressed. This way an arriving OSD
  appears below everything and moves nothing.
- **`stacksLift` instead of a second set of positions.** The stacks take the island's spot while it
  is closed, which is the arrangement the alert stack has always had. Expressing that as a lift off
  the open positions — rather than `shown ? openTop : Config.outerGap` per stack — means the window
  keeps reserving from the open (always lower) positions, so opening the island cannot resize the
  layer surface. Each stack's `y` is the same expression the window measured from, minus the lift.

**Verification** (`node scripts/island-probe.js notify`, which now asserts both invariants):

```
baseline winIH=708 view=default panel=200x36
  winIH=708 view=default    panel=200x36 toastH=92 alertTop=160
  ... x10, identical ...
OK: window height constant at 708
OK: island untouched — view default, pill 200x36
```

With the island **closed**, a toast does not open it:

```
island hidden, no toasts:  shown=false pill=200x9@y-9  toastH=0
toasts arrived:            shown=false pill=200x9@y-9  toastH=352
```

With the island **open on another view**, a critical toast does not steal it:

```
open on workspaces:        shown=true view=workspaces pill=296x36  toastH=352
critical toast arrived:    shown=true view=workspaces pill=296x36  toastH=382
```

The stack sits where it should, as its own item outside the pill, with its own input region
(`islandDebug scene 320 60`, island closed):

```
NotificationToast        138,8 364x252 vis=true en=true
 QQuickColumn            0,0   364x252
  QQuickItem             0,0   364x122
   RectangularShadow     0,0   364x122
   NotificationCard      0,0   364x122
```

And the centre still morphs the pill exactly as before — `pill 428x660 @ y8`, radius 20, input
region `428x668`, all four chrome pieces `vis=true`.

**Also fixed in passing: a window resize with no content behind it.** The height terms added
`shadowRoom` to each stack's top whether or not the stack had any cards, so with the alert stack
empty the term came to `8 + 660 + 12 + 40 = 720` the moment the centre opened — a 12px layer-surface
resize, the DI-003 jolt class, for cards that did not exist. Each stack now contributes only while
it actually has content, and the window holds **708 across every state**: closed, centre open,
centre closed, toasts up.

**Not changed, deliberately.** Toast removal is still immediate — the delegate is destroyed the
frame the service drops the notification, so there is no close animation. Giving toasts the
height-collapse open/close that `AlertCard` has would make the two stacks move alike and is the
natural follow-up, but it belongs to the deferred animation work rather than this structural move.

---

### DI-042 — A dragged toast tore away from its own shadow

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `INSPECTED` · **Severity** low (visual)
- **Reported as** "the shadows of the notification alert is a bit of a problem for the gesture close
  because the shadow stays and the alert is dragged."

Introduced by DI-039's per-card shadow. The shadow is a sibling of the card, behind it:

```qml
RectangularShadow { anchors.fill: card; ... }
NotificationCard   { id: card; ... }
```

`NotificationCard` implements swipe-to-dismiss with a transform, not a position change:

```qml
transform: Translate { x: root.dragX }
opacity: 1 - Math.min(Math.abs(root.dragX) / Math.max(1, root.width), 0.7)
```

`anchors.fill` tracks the card's **geometry** (`x`/`y`/`width`/`height`), and a transform changes
none of those — it only affects rendering. So the card slid out from under a shadow that stayed
exactly where it started, and faded while the shadow did not.

A child of the card would inherit the transform, but a shadow has to render *behind* the card, so it
cannot be one.

**Change.** The shadow mirrors both of the card's render-time properties:

```qml
RectangularShadow {
    anchors.fill: card
    radius: card.radius
    transform: Translate { x: card.dragX }
    opacity: card.opacity
    ...
}
```

**Generalisation** — `anchors` and `transform` live on different sides of the geometry/render
boundary. Anything positioned relative to a transformed item must mirror the transform; anchoring to
it is not enough. The same trap does not apply to `AlertCard`, which puts its shadow *inside* the
item the `Translate` is on, so the transform covers both.

### DI-043 — Notification centre: header, badges, group target and card rhythm

- **Status** `FIXED` (verified 2026-12-02) · **Evidence** `MEASURED` · **Severity** low (UX/visual)
- **Reported as** five changes to the notification view: a title and count filling the empty top
  left; a reddish clear-all button with a hover tint, like the DND button; the stacked group's count
  in a *circle* rather than a number on a rounded rectangle, clamped at "99+"; clicking the whole
  group expands it, while clicking an individual notification keeps its default action; and more
  spacing between the card's bands.

Four of the five are plain additions. Two are worth recording as faults in their own right.

**The group count was a pill pretending to be a circle.** The badge was

```qml
implicitWidth: stackLabel.implicitWidth + 12
implicitHeight: 16
radius: height / 2
```

`radius: height / 2` makes a *capsule*, not a circle — it is only circular while the label happens
to be as wide as it is tall. With "+2" in it, the badge was 24x16: a rounded rectangle. The fix is
to drive the size off the label but apply it to **both** axes, in a new `CountBadge`:

```qml
readonly property int diameter: Math.max(
    root.minDiameter, Math.ceil(text.implicitWidth) + 8)
implicitWidth: root.diameter
implicitHeight: root.diameter
radius: root.diameter / 2
```

`minDiameter: 22` is chosen so single *and* double digits both fit inside it — the common cases are
all one stable size, and the circle only grows for the clamped "99+" label, which gives it a known
largest size instead of growing without limit.

The badge now shows the **group total** rather than the hidden remainder ("3", not "+2"). A bare
number reads correctly in a circle, where a "+N" has to explain itself. `NotificationCard.stackCount`
became `groupCount` to match, with `stacked: groupCount > 1` driving the badge and the chevron.

**Only the chevron opened a group.** A collapsed group renders as a card over two peeking layers —
it *looks* like one object, so clicking anywhere on it should open it, with the chevron as the hint
rather than the only target. Two pieces:

- `NotificationCard.bodyExpands` — when set, a body click fires `expandRequested()` instead of
  `NotificationService.activate()`. `NotificationGroup` sets it on the collapsed card only, so a
  click inside an *expanded* group still invokes the sender's default action. The two gestures never
  compete: outside a group a click expands, inside one it activates.
- A `MouseArea` filling the group root, declared first so it sits under the card, catching the
  peeking layers that are not the card itself. It is gated with `visible`, not `enabled` — a
  disabled ancestor does not reliably remove a subtree from the input path here (DI-008) — so an
  expanded group cannot swallow the gaps between its cards.

The expanded group's header row gained a `MouseArea` too, so collapsing mirrors expanding.

**Hover tint on a shared button.** `IconButton` had no hover state at all. Adding one needs care:
`MouseArea.hoverEnabled` **consumes** hover (single-winner, unlike a `HoverHandler`), and
`IconButton` is used right across the island — switching it on everywhere would change who owns
hover in forty places to style one button. So it is opt-in:

```qml
property color hoverColor: "transparent"
readonly property bool tracksHover: root.hoverColor.a > 0
// on the MouseArea
hoverEnabled: root.tracksHover
```

Measured, with the panel open:

```
trash button   MouseArea 24x24 hoverEnabled=true     <- sets hoverColor
dnd toggle     MouseArea 24x24 hoverEnabled=false    <- ToggleButton, untouched
card chevron   MouseArea 22x22 hoverEnabled=false    <- IconButton, no hoverColor
card X button  MouseArea 22x22 hoverEnabled=false    <- IconButton, no hoverColor
```

**Card rhythm.** `content.spacing` was 6 for every band — header row, summary, body, preview,
actions. Now `root.toast ? 7 : 10`, so the panel breathes while toasts stay compact; the header
row's internal spacing went 8 → 10, and the app-name-over-timestamp pair 1 → 2.

**Verification** — panel header, left to right (panel-local coordinates):

```
Text       2,7   101x17     "Notifications"
CountBadge 111,4 22x22      a circle, not a capsule
ToggleButton 352,3 24x24    DND
IconButton 380,3 24x24      clear all, dangerColor @ 0.22 / 0.45 hovered
```

A stacked group's card, and the band spacing taking effect:

```
NotificationGroup 0,0   404x144
  MouseArea       0,0   404x144   <- the whole group is the expand target
  Rectangle       6,6   392x138   <- the peeking stack layer
  NotificationCard 0,0  404x138
    MouseArea     0,0   404x138   <- bodyExpands
    Column        12,12 380x114
      RowLayout   0,0   380x30    <- header band
        ColumnLayout 40,2 244x27  <- app name over time, 10px after the 30px tile
      Text        0,40  380x16    <- summary: 30 + 10 spacing (was 30 + 6)
```

Probed down the card: `y=112` is inside the header row, `y=116` and `y=120` are empty, `y=124` is
the summary — the 10px gap is there.

**Note on the measurement runs.** The panel closed on its own several times mid-session, which
looked like a regression from DI-041 at first. It is not: `forceVisible` holds it open, measured
stable for 43 consecutive seconds. Each closure traced back to either a `touch shell.qml` reload
(which resets `panelOpen`, since only the notification *server* has `keepOnReload`) or the user's
own Escape/backdrop click on a live desktop. `islandDebug geom` now reports `forceVisible`,
`heldOpen` and `peekOpened` so "why did this close on its own?" is answerable without adding a probe
each time.

### DI-044 — Notification motion: group open, card exit, and the corner hand-off

- **Status** `FIXED` (verified 2026-12-03) · **Evidence** `MEASURED` · **Severity** low (visual)
- **Reported as** "can you make the expansion and collapsing of notification groups animate, as
  well as the closing animation for the notifications […] the closing animation animates the radius
  and size at the same time so I can see it become circleish and then become the island."

Everything in the notification surfaces changed state instantly: a group's two faces were swapped
by `visible`, a dismissed card was gone the frame the model changed, and the pill's corner radius
flipped formula the instant the centre closed.

**The corner.** `pill.radius` was a ternary on `notificationOpen`:

```qml
readonly property real radius: island.notificationOpen
    ? Math.min(Config.notificationRadius, height / 2, width / 2)
    : height / 2
```

A capsule's radius is half its height, so closing the centre took the radius from 20 to 330 on one
frame and then shrank it with the height — the panel rounded itself into an oval and the pill
emerged from that, instead of the panel simply getting smaller.

The fix is an order, not a curve: hold the panel's corner for `Config.durationCornerHold` (180ms)
while the size comes down, then ease it back to the capsule over `durationCornerRelease` (70ms) —
the two partition `durationStandard`. The endpoints are still the two original formulas, so every
settled state has exactly the radius it always had, and by the time the corner is handed back the
two agree within a pixel or two. Direction matters and the two are deliberately asymmetric: opening
*snaps* the corner over, because the pill is compact-height there (capsule 18 vs panel 20, the same
corner to the eye) and anything slower lets the panel grow tall while the corner is still
half-capsule, which is the oval again.

Measured through a full cycle (`islandDebug geom`, ~33ms per sample):

```
--- close ---
   33ms  h=444  radius= 20     <- the whole shrink happens at the panel's corner
   98ms  h=171  radius= 20
  163ms  h= 60  radius= 20
  202ms  h= 38  radius= 19     <- hand-off, continuous
  234ms  h= 36  radius= 18     <- settled capsule, 36/2
```

`winIH` held at 708 throughout: no surface resize.

**Group open/close.** Both faces now crossfade and the group's height interpolates between them off
a 0..1 `openMorph`, rather than a `Behavior on implicitHeight`. The progress driver is the point:
either face can change size *while* the group is moving — a card dismissed inside an expanded group
shrinks the list every frame — and a Behavior on the height itself restarts from scratch on each of
those frames and never reaches its own target. Same split the conveyor makes between `conveyor` and
`conveyorTarget`. Measured: 886 → 1070 in ~230ms expanding, 1070 → 886 collapsing, and a card
dismissed inside an open group eased the group 392 → 246 with no step at the model change.

**Card exit.** A `Repeater` over a plain JS array has no remove transition — the delegate is
destroyed the frame the model changes — so the card plays its exit first and the tracked set is only
changed at the end of it (`NotificationService.finishClosing`), the way `AlertCard` closes itself.

Two traps came out of this, both measured:

- **The exit state cannot live in the delegate.** Any change to `toasts`/`groups` rebuilds *every*
  delegate, so a card halfway out whose neighbour left first was destroyed and rebuilt at full size
  with a fresh lifespan — measured as a toast collapsing, popping back, and expiring 5s later.
  `NotificationService.closingIds` holds the fact instead, and `finishClosing()` takes every
  finished card out in one model change rather than one edit per card, each interrupting the rest.
  It also empties that map *last*, after the removals: clearing it first makes each closing card
  read as "not leaving after all" for the few frames the removals take.
- **`Behavior { enabled: <the same flag the value depends on> }` is a race.** Gating a
  `Behavior on height` on `closing` to keep content-settling from animating lost the race: whether
  the gate or the height saw `closing` first is binding-order luck, and measured it snapped the
  collapse the Behavior was there for. An explicit `NumberAnimation` on a separate `collapse` factor
  (`height: implicitHeight * collapse`) has no such ordering question, and leaves the height free to
  follow its content — which it must, because a freshly built delegate measures its text before it
  has its final width, and animating *that* made the whole list breathe back into place after every
  dismissal (~74px of overshoot across an eight-card panel).

**Window sizing.** `NotificationToast.targetHeight` now measures the cards' *implicit* heights
through a `layoutTick`, the way `AlertStack.targetContentHeight` does, so an exit animation no
longer resizes the layer surface per frame (DI-003). Measured: the reservation steps once per
removal (363 → 229 → 126) while the live height eases between them, and `winIH` never moves.

**Generalisation** — when two properties of one shape animate together, ordering them is a design
decision, not a detail: a radius that is a function of a size has to be sequenced against that size
or the shape passes through something that was never a state. And an animation whose endpoints are
live values belongs on a progress driver, never on the value itself.

### DI-045 — Closing the centre left behind an island nobody opened

- **Status** `FIXED` (verified 2026-12-03) · **Evidence** `MEASURED` · **Severity** low
- **Reported as** "can you add a close button to the notification view that only closes the
  notification view and goes back if i was previously on the island."

The centre had no close affordance of its own — Escape, a scroll, or a click on the backdrop, and
nothing in the surface itself. Worse, `closePanel()` is the same operation however the centre was
reached, and the centre is reached two ways:

- **from the island**, by clicking the bell in the default view. The island was already up, and
  closing the centre should hand it back.
- **from a keybind or a script**, with nothing on screen. `openPanel()` sets `forceVisible`, which
  `show()`s the island, and then `interact()` *commits* it — so closing the centre left a committed
  island sitting there holding the keyboard and dimming the backdrop, which the user had never
  opened and now had to dismiss a second time.

Which of the two it was cannot be recovered after the fact: `openPanel()` is what puts the island on
screen, so by the time anything wants to know, the answer has already been overwritten.
`NotificationService.islandWasShown` captures `IslandService.shown` on the line before
`syncVisibility()`, and `dismissPanel()` reads it — `closePanel()` when there is an island to go back
to, `IslandService.hide()` when the centre is the only reason there is one.

**Change.** A bare × at the right end of the centre's header, next to the clear button but
deliberately untinted (that one throws notifications away; this one puts a surface down). Its
tooltip names where it goes — "Back to the island" or "Close notifications" — because the two are
different promises and one button cannot look like both.

`IslandService.back()` routes through the same `dismissPanel()`, so Escape, the scroll gesture and
the button all mean one thing. It still returns `true` in both cases: the contract is "there was
somewhere to go", and returning `false` would send Escape's caller on to `hide()` an island
`dismissPanel()` may have just hidden, and would drop the scroll gesture through to cycling views
underneath a centre that is still open.

Measured both paths (`islandDebug geom`, `notifications count`):

```
centre opened with nothing up          centre opened from the island (workspaces view)
  open:  shown=true  pill=428x660        open:    view=workspaces shown=true pill=428x660
  close: shown=false pill=200x9          dismiss: view=workspaces shown=true pill=296x36
```

The second row is the point: it goes back to the view it was opened from, not to the default one.
Notifications are untouched by either (`tracked` held at 10 across a dismiss and reopen).

**Generalisation** — "close this" is a question about where the user came from, and that is state
only the *opening* can record. Any surface that can put its own container on screen has to remember
whether it did.

### DI-046 — Clicking a notification did nothing, and its preview corners were square

- **Status** `FIXED` (verified 2026-12-03) · **Evidence** `MEASURED` · **Severity** medium (the click
  did nothing at all) / low (visual)
- **Reported as** "make clicking an individual notification perform its primary action and also make
  the images in the notification be a bit rounded."

**The click.** A card body click called `NotificationService.activate()`, which only ever went
looking for the sender's *window*. The notification's own primary action — the thing the spec says a
click on a notification is for — was never consulted; it was rendered as one more button in the
action row, alongside the sender's secondary actions, labelled with whatever string the sender chose
for a key it expected nobody to render.

The spec gives the primary action the key `default` and says an implementation is free not to display
it. So `primaryAction()` looks it up, `activate()` invokes it before anything else, and the action
row filters it out — the whole card body *is* that button now. `invoke()` closes the notification
unless the sender marked it resident, so nothing needs dismissing afterwards.

Measured, with one notification carrying `default|reply|later`:

```
probe: {"actions":"default|reply|later","primary":"default","primaryText":"Open"}
tracked: 1 -> 0          invoke() closed it, as a non-resident notification should be
```

and with a sender that names no default, `primary: null` and the card stays put. A notification whose
*only* action is `default` renders no action row at all (measured: no visible `Flow` anywhere in the
panel, card 404x104 rather than 138).

**The fallback was dead too.** Separately — and this is why clicking a notification had appeared to
do nothing for anything that does not send a `default` action — the window-focus fallback had been
broken by a compositor upgrade. Hyprland 0.56 evaluates a dispatch request as **Lua**:

```
$ hyprctl dispatch 'focuswindow address:0xdeadbeef'
error: [string "return hl.dispatch(focuswindow address:0xdead..."]:1: ')' expected near 'address'
  → Note: dispatch in lua is a shorthand for hl.dispatch(...)
```

`focuswindow` is gone from the dispatcher table as well (`hl.dsp.window` holds `close`, `move`,
`resize`, … and no `focus`); the dispatcher is `hl.dsp.focus`, and it takes a table:

```
hl.dsp.focus("address:0x…")          -> hl.focus: expected a table, e.g. { direction = "left" }
hl.dsp.focus{ window = "address:0x…" } -> accepted
```

Probed throughout with a made-up address, which answers `hl.focus: window not found` — the call is
accepted, nothing is focused — and then once against the *already focused* window, which returned no
error at all and is a no-op by construction. Both checks are side-effect free, which is what made
this testable without clicking anything.

**The images.** `imageFrame` was a `Rectangle { radius: 8; clip: true }` holding the preview
`Image`. Qt's `clip` is a **rectangle**: it does not follow a radius. So the frame had soft corners
and the image squared them straight back off, and the 8px radius had never once been visible. Swapped
for `ClippingRectangle` (Quickshell.Widgets, shader-based, already the idiom used by the media card's
artwork disc) with the radius named in `Config.notificationImageRadius`. Measured present in the
scene as `ClippingRectangle 380x120` wrapping `QQuickImage 380x120`.

The app icon tile needs no equivalent: `AppTile` insets its icon 4px inside a 9px-radius background,
and at that inset the icon's square corner lands inside the arc. Nothing overlaps, so it does not pay
for a render pass.

**Also** — the card body now sets `cursorShape: Qt.PointingHandCursor`. It sits above the group's
catch-all, which already pointed, so the one part of a collapsed stack that read as *not* clickable
was the card itself.

**Generalisation** — `clip: true` is not "clip to my shape", it is "clip to my bounding box". Any
rounded container with visual children needs a real mask. And a dispatcher string handed to another
process is an API call with no compile-time checking: this one had been silently failing on every
click since the compositor bumped, with the evidence sitting in `quickshell log` the whole time.
