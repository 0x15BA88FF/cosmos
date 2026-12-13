#!/usr/bin/env node
//
// Runtime probe for the Quickshell Dynamic Island.
//
// Wraps the `islandDebug` IPC target (modules/island/IslandDebug.qml) with the
// measurement recipes that actually catch island bugs. Every diagnosis in
// files/quickshell/DYNAMIC_ISLAND.md was produced with these.
//
// Usage:
//   node scripts/island-probe.js geom                 one-shot geometry dump
//   node scripts/island-probe.js surfaces             surface realisation invariant
//   node scripts/island-probe.js scene <x> <y>        item stack at a window point
//   node scripts/island-probe.js hover [view]         who owns hover across the panel
//   node scripts/island-probe.js watch <ms> <n>       sample geometry over time
//   node scripts/island-probe.js cycle                measure grow vs shrink symmetry
//   node scripts/island-probe.js notify               toast must not touch the island
//
// IMPORTANT, and the reason an earlier investigation was void: a cursor warp
// delivers wl_pointer.enter/leave when it crosses a surface boundary, but does
// NOT deliver motion within a surface. Hover results are only valid on a fresh
// entry, so every hover probe here parks the cursor off the island first.
//
// Requires: hyprctl, quickshell, and a running shell. On a Lua Hyprland config
// `hyprctl dispatch movecursor X Y` is a silent syntax error -- use the
// hl.dsp.cursor.move form below.

const { execSync } = require("child_process");

const CONFIG = process.env.ISLAND_PROBE_CONFIG || "default";

function sh(cmd) {
  try {
    return execSync(cmd, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch (e) {
    return "";
  }
}

const ipc = (target, ...args) =>
  sh(`quickshell -c ${CONFIG} ipc call ${target} ${args.join(" ")}`);
const island = (...a) => ipc("island", ...a);
const debug = (...a) => ipc("islandDebug", ...a);
const sleep = ms => sh(`sleep ${ms / 1000}`);
const warp = (x, y) =>
  sh(`hyprctl dispatch 'hl.dsp.cursor.move({x=${Math.round(x)},y=${Math.round(y)}})'`);

function json(s, fallback = null) {
  try { return JSON.parse(s); } catch (e) { return fallback; }
}

const geom = () => json(debug("geom"));
const surfaces = () => json(debug("surfaces"));
const scene = (x, y) => json(debug("scene", x, y), []);

function monitor() {
  const list = json(sh("hyprctl monitors -j"), []);
  const m = list.find(x => x.focused) || list[0];
  if (!m) die("no monitor reported by hyprctl");
  return m;
}

function die(msg) {
  console.error(`island-probe: ${msg}`);
  process.exit(1);
}

// Window origin on screen. The island is top-anchored and horizontally
// centred, so window-space x maps to screen x by this offset.
function origin(g, m) {
  return { x: Math.round((m.width - g.window.w) / 2), y: 0 };
}

// Park the cursor somewhere the island's input region does not cover, so the
// next warp onto it produces a real surface enter.
function parkOff(g, o) {
  warp(o.x + g.panel.x + g.panel.w / 2, Math.max(300, g.inputRegion.h + 200));
  sleep(120);
  island("interact");
}

function cmdGeom() {
  const g = geom();
  if (!g) die("no response from islandDebug -- is the shell running?");
  console.log(JSON.stringify(g, null, 2));
}

function cmdSurfaces() {
  const s = surfaces();
  if (!s) die("no response from islandDebug");
  console.log(JSON.stringify(s, null, 2));

  // The invariant: at most one pill surface may be VISIBLE.
  //
  // Tested on `visible` alone, deliberately. DI-008 proved that `enabled:
  // false` on a surface root does not keep its descendants out of the input
  // path -- inner MouseAreas stayed effectively enabled and owned pointer
  // events. So a surface that is merely disabled still counts as live, and
  // only `visible: false` (or being unloaded) actually removes it.
  const live = Object.entries(s)
    .filter(([, v]) => v && typeof v === "object" && "visible" in v)
    .filter(([, v]) => v.visible);
  console.log(
    live.length <= 1
      ? `\nOK: ${live.length} surface(s) visible`
      : `\nVIOLATION (DI-008): ${live.length} surfaces visible: ` +
        live.map(([k, v]) => `${k}(enabled=${v.enabled})`).join(", "));
}

function cmdScene(x, y) {
  if (x === undefined || y === undefined) die("usage: scene <x> <y>");
  const items = scene(x, y);
  if (!items.length) die(`nothing at window point (${x},${y})`);
  for (const i of items) {
    const hover = i.hover === null ? "" :
      `  ${i.hoverKind}=${i.hover} hoverEnabled=${i.hoverEnabled}`;
    console.log(
      "  " + " ".repeat(i.depth) + i.kind.padEnd(24) +
      ` ${i.w}x${i.h} @(${i.x},${i.y}) vis=${i.visible} en=${i.enabled}` +
      ` op=${i.opacity} z=${i.z} clip=${i.clip}${hover}`);
  }
}

// Sweep the panel and report which item actually owns hover at each x. Catches
// the whole class of "an invisible thing is stealing my input" bugs.
function cmdHover(view) {
  const m = monitor();
  warp(m.width - 60, m.height - 60); sleep(250);
  island("hide"); sleep(600);
  island("display"); sleep(900);
  if (view === "status") { island("openStatus"); sleep(900); }
  island("interact");

  const g = geom();
  if (!g) die("no response from islandDebug");
  const o = origin(g, m);
  console.log(`view=${g.view}  panel=(${g.panel.x},${g.panel.y}) ${g.panel.w}x${g.panel.h}` +
              `  inputRegion=${g.inputRegion.w}x${g.inputRegion.h}  origin=${o.x}`);
  console.log("\nwinX  owner of hover");

  const cy = Math.round(g.panel.y + g.panel.h / 2);
  for (let x = g.panel.x + 6; x < g.panel.x + g.panel.w - 4; x += 10) {
    parkOff(g, o);
    warp(o.x + x, cy); sleep(280); island("interact");

    const items = scene(x, cy);
    const hot = items.filter(i => i.hover === true);
    let owner = "-none-";
    if (hot.length) {
      const h = hot[hot.length - 1];
      const idx = items.lastIndexOf(h);
      let parent = "?";
      for (let k = idx - 1; k >= 0; k--) {
        if (items[k].depth < h.depth && !items[k].kind.startsWith("QQuick")) {
          parent = items[k].kind; break;
        }
      }
      // The parent-relative x disambiguates repeated siblings (the status
      // view's nine identically sized meters, pinned app icons, workspaces).
      owner = `${parent} / ${h.kind} ${h.w}x${h.h} @x=${h.x}`;
    }
    // More than one item claiming hover at once is itself a finding: stacked
    // hover-accepting areas are what DI-008/DI-009 were about.
    const extra = hot.length > 1
      ? `   [${hot.length} items claim hover: ${hot.map(i => i.kind + "@" + i.x).join(", ")}]`
      : "";
    console.log(`${String(x).padStart(4)}  ${owner}${extra}`);
  }
}

function cmdWatch(every, count) {
  const ms = Number(every) || 40;
  const n = Number(count) || 25;
  const t0 = Date.now();
  for (let i = 0; i < n; i++) {
    const g = geom();
    if (g)
      console.log(
        String(Date.now() - t0).padStart(5) + "ms  " +
        `view=${g.view.padEnd(10)} panel=${String(g.panel.w).padStart(3)}x${String(g.panel.h).padStart(3)}` +
        ` winIH=${g.window.ih} clip=${g.panel.clip}` +
        ` conveyor=${g.conveyor.value.toFixed(3)} centreH=${g.heights.notificationSurface}` +
        ` toastH=${g.heights.toastStackHeight} alertTop=${g.heights.alertStackTop}`);
    sleep(ms);
  }
}

// Grow vs shrink symmetry (DI-004). Expansion and contraction should settle in
// comparable time, and width should move from the first frame in both.
function cmdCycle() {
  const m = monitor();
  warp(m.width - 60, m.height - 60); sleep(250);
  island("hide"); sleep(600); island("display"); sleep(900);

  const widths = [];
  const run = (label, n) => {
    console.log(`\n=== ${label} ===`);
    const t0 = Date.now();
    island("cycle");
    const seen = [];
    for (let i = 0; i < n; i++) {
      const g = geom();
      if (g) {
        seen.push([Date.now() - t0, g.panel.w]);
        console.log(`${String(Date.now() - t0).padStart(5)}ms  view=${g.view.padEnd(12)}` +
                    ` panelW=${String(g.panel.w).padStart(3)} conveyor=${g.conveyor.value.toFixed(3)}`);
      }
      sleep(35);
      island("interact");
    }
    const settled = seen.findIndex((p, i) => i > 2 && p[1] === seen[seen.length - 1][1]);
    console.log(`  start=${seen[0][1]} end=${seen[seen.length - 1][1]}` +
                ` settled~${settled >= 0 ? seen[settled][0] : "?"}ms`);
    widths.push(seen);
  };

  run("cycle 1 (default -> workspaces)", 14);
  run("cycle 2 (workspaces -> applications)", 14);
  run("cycle 3 (applications -> actions)", 14);
  run("cycle 4 (actions -> default, the big contraction)", 18);
}

// A toast must not disturb the island (DI-041) and must not resize the layer
// surface (DI-003).
//
// Toasts are an alert surface, not an island view: they float below the island
// in their own stack. So the island's view, its pill geometry and the window's
// height all have to come out of an arriving notification unchanged — only
// toastStackHeight may move.
function cmdNotify() {
  island("display"); sleep(800);
  const before = geom();
  console.log(`baseline winIH=${before.window.ih} view=${before.view}` +
              ` panel=${before.panel.w}x${before.panel.h}`);

  sh(`dbus-send --session --print-reply=literal ` +
     `--dest=org.freedesktop.Notifications /org/freedesktop/Notifications ` +
     `org.freedesktop.Notifications.Notify string:"island-probe" uint32:0 string:"" ` +
     `string:"Probe toast" string:"measuring surface resize" array:string: ` +
     `dict:string:variant: int32:5000`);

  const heights = new Set();
  const pills = new Set();
  const views = new Set();
  for (let i = 0; i < 10; i++) {
    const g = geom();
    if (g) {
      heights.add(g.window.ih);
      pills.add(`${g.panel.w}x${g.panel.h}`);
      views.add(g.view);
      console.log(`  winIH=${g.window.ih} view=${g.view.padEnd(10)}` +
                  ` panel=${g.panel.w}x${g.panel.h}` +
                  ` toastH=${g.heights.toastStackHeight} alertTop=${g.heights.alertStackTop}`);
    }
    sleep(60);
  }

  console.log(heights.size === 1
    ? `\nOK: window height constant at ${[...heights][0]}`
    : `\nVIOLATION (DI-003): window resized during the toast: ${[...heights].join(" -> ")}`);
  console.log(pills.size === 1 && views.size === 1
    ? `OK: island untouched — view ${[...views][0]}, pill ${[...pills][0]}`
    : `VIOLATION (DI-041): the toast disturbed the island:` +
      ` views ${[...views].join(" -> ")}, pill ${[...pills].join(" -> ")}`);
}

const [cmd, ...rest] = process.argv.slice(2);
switch (cmd) {
  case "geom": cmdGeom(); break;
  case "surfaces": cmdSurfaces(); break;
  case "scene": cmdScene(rest[0], rest[1]); break;
  case "hover": cmdHover(rest[0]); break;
  case "watch": cmdWatch(rest[0], rest[1]); break;
  case "cycle": cmdCycle(); break;
  case "notify": cmdNotify(); break;
  default:
    console.log(require("fs").readFileSync(__filename, "utf8")
      .split("\n").filter(l => l.startsWith("//")).join("\n"));
}
