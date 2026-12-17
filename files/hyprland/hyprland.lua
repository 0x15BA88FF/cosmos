-- Variables
terminal = "ghostty"
browser = "zen"
fileManager = "nautilus"
notes = "obsidian"
volumeMixer = "pavucontrol"

-- Exec
--
-- Guarded, and the guard is load-bearing now that this file loads a plugin:
-- Hyprland parses the whole config a second time during startup when it does,
-- so an `hl.on` at the top level registers its handler twice and the startup
-- execs run twice with it -- a second `quickshell` racing the first for the
-- same instance lock. A sentinel in `_G` costs nothing if the second parse
-- gets a fresh Lua state (nothing was double-registered either way) and is the
-- whole fix if it does not.
if not _G.cosmos_startup_registered then
	_G.cosmos_startup_registered = true

	hl.on("hyprland.start", function()
		hl.exec_cmd("quickshell")
		hl.exec_cmd("systemctl --user start hyprland-session.target")
	end)
end

-- Plugins
--
-- hyprglass draws the window glass: the blur behind a translucent window, the
-- refraction and chromatic fringing at its edges, and the lit bevel that makes
-- it read as a slab with thickness rather than a tinted hole. It replaces
-- Hyprland's own `decoration:blur` for windows, which is commented out below.
--
-- Loaded from HYPR_PLUGIN_DIR rather than by a literal path: the path is a Nix
-- store hash that changes whenever the plugin is rebuilt, and this file is
-- static data linked out of the store, not a template. modules/hyprland.nix
-- sets the variable.
--
-- Nothing at this file's top level may block on a command, for the re-parse
-- reason above: at that point Hyprland is not up yet, so a `hyprctl` or an
-- `os.execute` that waits would hang the session start rather than fail. Every
-- command here already runs from `hyprland.start`.
--
-- The plugin is version-locked to Hyprland (see overlays/hyprglass). If it
-- ever stops drawing after a Hyprland bump, `hyprctl hyprglass status` says so
-- in one line -- "Paused: built for Hyprland 0.56, running 0.57" -- and the
-- `if` below is what keeps a mismatch from also filling `hyprctl configerrors`
-- with unknown-option noise.
local plugin_dir = os.getenv("HYPR_PLUGIN_DIR")
if plugin_dir then
	hl.plugin.load(plugin_dir .. "/lib/libhyprglass.so")
end

-- Mods
local mainMod = "SUPER"
local subMod = "ALT"

-- Key binds
local vimdirkey = { "h", "l", "k", "j" }
local arrowkey = { "Left", "Right", "Up", "Down" }
local focusdir = { "l", "r", "u", "d" }

hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Window: Close active" })

for i = 1, 4 do
	hl.bind(
		mainMod .. " + " .. arrowkey[i],
		hl.dsp.focus({ direction = focusdir[i] }),
		{ description = "Window: Focus " .. arrowkey[i] }
	)
	hl.bind(
		mainMod .. " + " .. vimdirkey[i],
		hl.dsp.focus({ direction = focusdir[i] }),
		{ description = "Window: Focus " .. arrowkey[i] }
	)

	hl.bind(
		mainMod .. " + CTRL + " .. arrowkey[i],
		hl.dsp.window.move({ direction = focusdir[i] }),
		{ description = "Window: Move " .. arrowkey[i] }
	)
	hl.bind(
		mainMod .. " + CTRL + " .. vimdirkey[i],
		hl.dsp.window.move({ direction = focusdir[i] }),
		{ description = "Window: Move " .. arrowkey[i] }
	)
end

-- Two dispatchers on one key: floating a tiled window leaves it wherever the
-- layout had it, which is rarely where you want a window you just floated.
-- Only the first carries the description, or the cheatsheet would list the
-- same key twice.
hl.bind(mainMod .. " + CTRL + F", hl.dsp.window.float(), { description = "Window: Float and centre" })
hl.bind(mainMod .. " + CTRL + F", hl.dsp.window.center())
hl.bind(mainMod .. " + CTRL + C", hl.dsp.window.center(), { description = "Window: Centre" })

-- Resize windows
hl.bind(
	mainMod .. " + SHIFT + CTRL + H",
	hl.dsp.window.resize({ x = -10, y = 0 }),
	{ description = "Window: Resize narrower" }
)
hl.bind(
	mainMod .. " + SHIFT + CTRL + J",
	hl.dsp.window.resize({ x = 0, y = 10 }),
	{ description = "Window: Resize taller" }
)
hl.bind(
	mainMod .. " + SHIFT + CTRL + K",
	hl.dsp.window.resize({ x = 0, y = -10 }),
	{ description = "Window: Resize shorter" }
)
hl.bind(
	mainMod .. " + SHIFT + CTRL + L",
	hl.dsp.window.resize({ x = 10, y = 0 }),
	{ description = "Window: Resize wider" }
)

-- Fullscreen toggle
hl.bind(
	mainMod .. " + F",
	hl.dsp.window.fullscreen({ action = "toggle" }),
	{ description = "Window: Fullscreen toggle" }
)

-- The omni launcher. It lives inside the dynamic island: the island morphs
-- into it and back, so there is no launcher window any more and nothing here
-- needs to know that changed — the IPC target kept its name.
--
-- One bind per mode, on the same key as the mode's prefix inside the launcher:
-- Super+Space for Apps, Super+/ for Actions, Super+= for Calculator,
-- Super+? for Dictionary, Super+. for Emoji, Super+\ for Shell,
-- Super+] for Windows, Super+; for Clipboard, Super+' for Theme,
-- Super+, for Wallpaper and Super+- for Keybinds.
--
-- Keybinds is the one that lists all of these, and everything else bound in
-- this file. It reads `hyprctl binds -j` rather than this file, so a bind
-- appears there by having a `description` and for no other reason — which is
-- why every bind below has one, including the ones whose job looks obvious
-- from the key.
--
-- **This list is every mode LauncherService declares, and it has to stay
-- that way.** Theme was the one that was missing: it had a prefix like the
-- others and no bind, so it was the only mode reachable solely by opening
-- the launcher first and typing at it. Adding a mode there means adding a
-- line here.
-- Pressing the same mode's key again closes the launcher; a different one
-- replaces the mode showing.
--
-- `mods` is the Dictionary's alone and is what makes its prefix a "?" rather
-- than the slash the key is called: the prefix is the character typed, so the
-- bind that matches it has to hold Shift. No collision with the
-- Super+Shift+<n> workspace binds below, which are digits.
--
-- Tapping Super on its own opens the base view, which lists the modes.
local launcherModes = {
	{ id = "apps", key = "Space", label = "Apps" },
	{ id = "actions", key = "slash", label = "Actions" },
	{ id = "calculator", key = "equal", label = "Calculator" },
	{ id = "dictionary", key = "slash", mods = "SHIFT", label = "Dictionary" },
	{ id = "emoji", key = "period", label = "Emoji" },
	{ id = "shell", key = "backslash", label = "Shell" },
	{ id = "windows", key = "bracketright", label = "Windows" },
	{ id = "clipboard", key = "semicolon", label = "Clipboard" },
	{ id = "theme", key = "apostrophe", label = "Theme" },
	{ id = "wallpaper", key = "comma", label = "Wallpaper" },
	{ id = "keybinds", key = "minus", label = "Keybinds" },
}

for _, mode in ipairs(launcherModes) do
	hl.bind(
		mainMod .. " + " .. (mode.mods and (mode.mods .. " + ") or "") .. mode.key,
		hl.dsp.exec_cmd("quickshell ipc call launcher toggleMode " .. mode.id),
		{ description = "Shell: Launcher (" .. mode.label .. ")" }
	)
end

-- Tap and release Super on its own.
--
-- `release = true` is what makes this a tap rather than a press: the launcher
-- opens when Super comes back *up*, so holding Super down to reach a combo
-- does not flash it open underneath on the way.
--
-- The modifier is named on both sides deliberately — `SUPER + SUPER_L` rather
-- than a bare `SUPER_L` — because Super is still held at the moment of its own
-- release, so the bind has to match a modmask that includes it.
--
-- Known wart, and it needs a live compositor to improve: Hyprland has no
-- notion of "this modifier was not used for anything". So this also fires on
-- the way out of Super+Q or Super+1, and the launcher toggles open after a
-- combo. Two ways to fix it, neither applied here because neither can be
-- verified without reloading the config:
--
--   * a `non_consuming` bind on `SUPER + catchall` that clears a flag this
--     bind then checks, so any Super combo disarms the tap;
--   * a kanata tap-hold on Super emitting a dedicated key (F13) on tap, bound
--     here instead of SUPER_L — which moves the decision to the layer that can
--     actually tell a tap from a hold.
hl.bind(
	mainMod .. " + SUPER_L",
	hl.dsp.exec_cmd("quickshell ipc call launcher toggle"),
	{ release = true, description = "Shell: Omni launcher" }
)

-- hl.bind(
--   mainMod .. " + Escape",
--   hl.dsp.exec_cmd("quickshell ipc call power toggle"),
--   { description = "Shell: Power menu" }
-- )

hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Window: Move" })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Window: Resize" })

for i = 1, 10 do
	hl.bind(
		mainMod .. " + " .. (i % 10),
		hl.dsp.focus({ workspace = tostring(i) }),
		{ description = "Workspace: Focus " .. i }
	)

	hl.bind(
		mainMod .. " + SHIFT + " .. (i % 10),
		hl.dsp.window.move({ workspace = tostring(i) }),
		{ description = "Window: Move to " .. i }
	)
end

hl.bind(
	mainMod .. " + Grave",
	hl.dsp.workspace.toggle_special("scratchpad"),
	{ description = "Workspace: Focus scratch pad" }
)
hl.bind(
	mainMod .. " + SHIFT + Grave",
	hl.dsp.window.move({ workspace = "special:scratchpad" }),
	{ description = "Window: Move to scratch pad" }
)

-- The keys with a picture on them. They carry descriptions like everything
-- else: the cheatsheet is the one place the full set is written down, and a
-- laptop's function row is exactly where "wait, is there a key for that"
-- happens — the mic mute is the one nobody finds by looking at the keyboard.
hl.bind(
	"XF86MonBrightnessUp",
	hl.dsp.exec_cmd("brightnessctl s 5%+ && quickshell ipc call osd brightness"),
	{ locked = true, repeating = true, description = "Setting: Brightness up" }
)
hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd("brightnessctl s 5%- && quickshell ipc call osd brightness"),
	{ locked = true, repeating = true, description = "Setting: Brightness down" }
)

hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+ -l 1.5 && quickshell ipc call osd volume"),
	{ locked = true, repeating = true, description = "Setting: Volume up" }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && quickshell ipc call osd volume"),
	{ locked = true, repeating = true, description = "Setting: Volume down" }
)

hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && quickshell ipc call osd volume"),
	{ locked = true, description = "Setting: Mute output" }
)

hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle && quickshell ipc call osd mic"),
	{ locked = true, description = "Setting: Mute microphone" }
)

hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal), { description = "App: Terminal" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "App: File manager" })
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(volumeMixer), { description = "App: Volume mixer" })

-- hl.bind(
--   mainMod .. " + W",
--   hl.dsp.exec_cmd("quickshell ipc call wallpaper toggle"),
--   { description = "Shell: Wallpaper picker" }
-- )

hl.bind(
	mainMod .. " + I",
	hl.dsp.exec_cmd("quickshell ipc call island toggle"),
	{ description = "Shell: Dynamic island pin/unpin" }
)

-- Notifications panel: the island pill morphs into the panel, and this is
-- the quick way to open/close it without clicking the bell
hl.bind(
	mainMod .. " + N",
	hl.dsp.exec_cmd("quickshell ipc call notifications toggle"),
	{ description = "Shell: Notifications panel" }
)

-- Control centre: what clicking the compact connectivity indicator opens.
-- The same key closes it again, like the notifications panel above.
hl.bind(
	mainMod .. " + C",
	hl.dsp.exec_cmd("quickshell ipc call island toggleControl"),
	{ description = "Shell: Control centre" }
)

-- ===========================================================================
-- The shell's actions, on keys
-- ===========================================================================
--
-- Everything here goes through one IPC call — `quickshell ipc call actions run
-- <id>` — rather than naming a command. The action catalogue
-- (files/quickshell/default/services/ActionsCatalog.qml) is the single place an
-- action is described, so a bind and the control centre's tile run the same
-- node: changing where screenshots are saved is one edit there and none here,
-- and `quickshell ipc call actions list` prints every id these can use.
--
-- `run` declines an action that is not ready rather than doing half of it, so a
-- bind for a tool that is not installed does nothing instead of failing
-- halfway.

local function action(id)
	return hl.dsp.exec_cmd("quickshell ipc call actions run " .. id)
end

-- ---- capture --------------------------------------------------------------
--
-- Print takes a shot in whatever area the Tools tile is set to, and the three
-- modifiers name an area outright without disturbing that setting.
--
-- **The three modifiers go through `recorder screenshot <area>`, not through a
-- catalogue action**, and that is not inconsistency for its own sake:
-- `capture.screenshot.region` and friends are `kind = "toggle"` nodes that
-- *select the area* for the next shot. They are the options behind the
-- Screenshot tile's chevron, not three ways of shooting. Bound to a key they
-- silently changed a setting and took no picture — which is exactly what these
-- four binds did until it was measured: `actions run` answered `true`, no file
-- appeared, and nothing anywhere said why.
--
-- `recorder screenshot <area>` shoots in the area it is given and leaves the
-- setting alone, which is what a key named after an area should do.
local function shoot(area)
	return hl.dsp.exec_cmd("quickshell ipc call recorder screenshot " .. area)
end

hl.bind("Print", action("capture.screenshot.shoot"), { description = "Capture: Screenshot" })
hl.bind("SHIFT + Print", shoot("region"), { description = "Capture: Screenshot region" })
hl.bind("CTRL + Print", shoot("window"), { description = "Capture: Screenshot window" })
hl.bind("ALT + Print", shoot("fullscreen"), { description = "Capture: Screenshot fullscreen" })

-- Super+Shift+S is region as well, because that is the chord every other
-- desktop uses for it and muscle memory is worth more than a free key.
hl.bind(mainMod .. " + SHIFT + S", shoot("region"), { description = "Capture: Screenshot region" })

-- Both recordings are start/stop on one key: the same press that begins one
-- ends it, which is what the tiles do and the only way a recording stays
-- stoppable when the panel is closed.
hl.bind(
	mainMod .. " + SHIFT + R",
	action("capture.video.record"),
	{ description = "Capture: Screen recording start/stop" }
)
-- `recorder toggleAudio` and not `actions run audio.start`: that node carries
-- `shown: !RecorderService.audioRecording`, so while a recording runs it is
-- hidden and `run` declines it — the key started a recording and then could not
-- stop one. The screen recording's node *is* a real toggle, so it stays an
-- action.
hl.bind(
	mainMod .. " + SHIFT + A",
	hl.dsp.exec_cmd("quickshell ipc call recorder toggleAudio"),
	{ description = "Capture: Audio recording start/stop" }
)

hl.bind(mainMod .. " + SHIFT + O", action("capture.ocr"), { description = "Capture: OCR a region to the clipboard" })
hl.bind(mainMod .. " + SHIFT + P", action("capture.picker"), { description = "Capture: Colour picker" })
hl.bind(mainMod .. " + SHIFT + D", action("speech"), { description = "Capture: Dictation start/stop" })

-- ---- power ----------------------------------------------------------------
--
-- **The four destructive ones are a three-modifier chord, deliberately.** The
-- catalogue marks logout, hibernate, reboot and shutdown `kind = "confirm"` —
-- in the panel each is a press-and-hold, because each throws away unsaved work
-- and the hold *is* the confirmation. A single keypress would walk straight
-- past that, so the chord is the keyboard's equivalent: Super+Ctrl+Shift is not
-- a thing you hit on the way to something else.
--
-- Lock and suspend are not destructive and are bound plainly.
-- All on Escape, which is the one key this family can own outright. Lock was
-- Super+L first and that is **already window-focus-right** — the hjkl loop near
-- the top of this file binds h/j/k/l alongside the arrows, so Super+L moves
-- focus and would have locked the session instead. Found by expanding the loops
-- and diffing against every literal bind, which is the only way to see it.
hl.bind(
	mainMod .. " + Escape",
	hl.dsp.exec_cmd("quickshell ipc call actions open power"),
	{ description = "Power: Menu" }
)
hl.bind(mainMod .. " + SHIFT + Escape", action("power.lock"), { description = "Power: Lock" })
hl.bind(mainMod .. " + CTRL + Escape", action("power.suspend"), { description = "Power: Suspend" })

hl.bind(mainMod .. " + CTRL + SHIFT + Q", action("power.logout"), { description = "Power: Log out" })
hl.bind(mainMod .. " + CTRL + SHIFT + R", action("power.reboot"), { description = "Power: Reboot" })
hl.bind(mainMod .. " + CTRL + SHIFT + P", action("power.shutdown"), { description = "Power: Shut down" })

-- Bound for completeness and expected to fail on this machine: the only swap
-- here is zram (modules/power.nix) and hibernation needs somewhere persistent
-- to write the image, so systemd refuses. The catalogue says the same thing in
-- its own comment. A host with real swap needs nothing changed.
hl.bind(
	mainMod .. " + CTRL + SHIFT + B",
	action("power.hibernate"),
	{ description = "Power: Hibernate (needs real swap)" }
)

-- ---- input devices --------------------------------------------------------
--
-- **Super+Shift+T is the way back from a disabled touchpad**, which is the
-- whole reason it is bound rather than left to the panel: switching off the
-- pointer you would use to switch it on again is a trap, and the keyboard is
-- the escape hatch. A shell restart also re-enables both, since neither flag is
-- persisted.
hl.bind(
	mainMod .. " + SHIFT + T",
	hl.dsp.exec_cmd("quickshell ipc call input-devices toggleTouchpad"),
	{ description = "Input: Touchpad on/off" }
)
hl.bind(
	mainMod .. " + CTRL + T",
	hl.dsp.exec_cmd("quickshell ipc call input-devices toggleScreenInput"),
	{ description = "Input: Touchscreen on/off" }
)

-- ---- the settings worth a key ---------------------------------------------
--
-- Night light and do-not-disturb, because they are the two settings reached for
-- without wanting to look at anything. Everything else in the catalogue — the
-- power profiles, Tailscale, kanata, gaming mode, the theme — is one
-- `Super+/` away by name, which is a better answer than a chord nobody
-- remembers.
hl.bind(mainMod .. " + SHIFT + N", action("night-light"), { description = "Setting: Night light" })
hl.bind(mainMod .. " + CTRL + N", action("dnd"), { description = "Setting: Do not disturb" })

-- MONITOR CONFIG
hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = 1,
})

hl.gesture({
	fingers = 3,
	direction = "swipe",
	action = "move",
})
hl.gesture({
	fingers = 3,
	direction = "pinch",
	action = "fullscreen",
})
hl.gesture({
	fingers = 4,
	direction = "horizontal",
	action = "workspace",
})
-- Four fingers down opens the island, four fingers up puts it away.
--
-- The direction is the literal one: the island hangs from the top edge, so
-- dragging down brings it out and pushing up sends it back.
--
-- Down calls `toggle`, the call Super+I is bound to, which commits the
-- island. The dim backdrop reads `IslandService.committed`, so committing is
-- precisely what makes the gesture arrive dimmed where the ambient `display`
-- did not. The cost of reusing that one call rather than inventing a second
-- way in: a second swipe down closes an island already open. Up stays the
-- deliberate way to put it away.
--
-- No collision with the four-finger horizontal workspace swipe above: that is
-- the other axis, and Hyprland resolves a gesture by finger count *and*
-- direction.
hl.gesture({
	fingers = 4,
	direction = "down",
	action = function()
		hl.dispatch(hl.dsp.exec_cmd("quickshell ipc call island toggle"))
	end,
})
hl.gesture({
	fingers = 4,
	direction = "up",
	action = function()
		hl.dispatch(hl.dsp.exec_cmd("quickshell ipc call island hide"))
	end,
})

hl.config({
	gestures = {
		workspace_swipe_distance = 700,
		workspace_swipe_cancel_ratio = 0.2,
		workspace_swipe_min_speed_to_force = 5,
		workspace_swipe_direction_lock = true,
		workspace_swipe_direction_lock_threshold = 10,
		workspace_swipe_create_new = true,
	},
	general = {
		-- Gaps and border
		gaps_in = 4,
		gaps_out = 8,
		gaps_workspaces = 50,

		-- No border at all. A drawn outline is the most 2D thing a window can
		-- have — it is the convention for "diagram of a window" — and once
		-- the shadow is doing the work of saying where the pane is, the line
		-- only flattens it back out. The edge now comes from the glass: the
		-- blur stops, and that is the edge.
		--
		-- Size rather than colour, so there is no 1px strip of nothing in the
		-- layout. The `col` block is gone with it; `active_border` is dead
		-- config at size 0, and leaving it would read as a cue that is simply
		-- not firing.
		--
		-- `resize_on_border` below still works: it grabs through
		-- `extend_border_grab_area`, which is 15px and independent of whether
		-- a border is drawn.
		border_size = 0,
		resize_on_border = true,

		no_focus_fallback = true,
		allow_tearing = true, -- This just allows the `immediate` window rule to work
		snap = {
			enabled = true,
			window_gap = 4,
			monitor_gap = 5,
			respect_gaps = true,
		},
	},
	decoration = {
		-- 2 = circle, higher = squircle, 4 = very obvious squircle
		-- Fuck clearly visible squircles. 100% Apple brainrot.
		rounding_power = 2.5,
		rounding = 18,

		-- Glass, and the loud half of "which window has focus".
		--
		-- The borders above say the same thing, but a one-pixel line at the
		-- edge of the screen is something you have to go looking for, and a
		-- window that is visibly further back than the one beside it is not.
		-- That was the complaint: the border alone was carrying a cue that
		-- needs to be readable from the middle of the screen.
		--
		-- The gap *between* these two is the cue, not either number on its
		-- own — and with hyprglass drawing the glass it is also the only
		-- thing that can carry it. The plugin resolves its settings per
		-- window from tags and presets, both of which are static rules; it
		-- has no notion of "the focused one", so a preset cannot say
		-- "contrastier while focused". What the glass responds to is the
		-- window's own alpha, because it is drawn *underneath* the window and
		-- shows through whatever the window leaves translucent.
		--
		-- Which makes these two numbers the focus cue directly:
		--
		--   0.85 focused   — about a seventh glass. Enough that the window you
		--                    are working in is visibly made of the stuff, while
		--                    six sevenths of it is still the app's own pixels,
		--                    which is what text needs to sit on.
		--   0.60 unfocused — two fifths glass: clearly a sheet of frosted
		--                    material with content behind it, without going so
		--                    far that a glance at it tells you nothing.
		--
		-- The 25 points between them is what carries focus, and it is the number
		-- to watch when either value moves — the pair can slide up and down
		-- together, but if the gap closes there is no focus cue left at all,
		-- because the glass has no notion of "the focused one" to fall back on.
		--
		-- Raising transparency further is a legibility question rather than a
		-- taste one, and the thing that gives out first is text on a light
		-- app background — `adaptive_dim` in the glass block below is the
		-- setting that buys headroom for it.
		--
		-- Worth knowing when these look like they are doing nothing: the glass
		-- is only as visible as what is behind it. A single maximized window
		-- over a dark patch of wallpaper looks solid at any of these values,
		-- and the same settings are obviously glass with a second window behind
		-- them. Judge a change on a busy backdrop or you are tuning blind.
		--
		-- Fullscreen opts out completely. A fullscreen window has nothing
		-- behind it but the wallpaper, so transparency there buys no depth
		-- and costs a full-screen glass pass; video and games are also
		-- exactly the content that must not be tinted by the desktop. It is
		-- also what keeps the plugin off them without a rule, via
		-- `skip_opaque_windows`.
		active_opacity = 0.85,
		inactive_opacity = 0.60,
		fullscreen_opacity = 1.0,

		-- ---- Hyprland's own blur: on, but not for the windows ------------
		--
		-- On, and this block is the live one — there used to be a commented
		-- copy of it sitting directly above a bare `enabled = true`, which is
		-- two definitions of the same thing with only one of them doing
		-- anything. Collapsed into this.
		--
		-- **It does not blur the glassed windows, and cannot.** hyprglass holds
		-- Hyprland's `noblur` property on every window it decorates — that is
		-- what `manage_window_blur` means, and it is deliberate on the plugin's
		-- side: it needs to composite the window's translucency against the raw
		-- framebuffer so it can do the blurring itself. So turning this on, or
		-- changing `size` and `passes` below, changes nothing at all on a
		-- normal window. The glass's own `blur_strength`, `blur_iterations`,
		-- `frost` and `frost_blur` are the knobs for that.
		--
		-- What it does cover is everything the plugin leaves alone, and that is
		-- the reason to have it on:
		--
		--   - **popups, menus and tooltips.** These render at their parent
		--     window's alpha, so they went see-through the moment the windows
		--     did, and hyprglass does not glass them. Without this they are
		--     panes of plain glass with text floating on them. This is the one
		--     job nothing else picks up.
		--   - input method candidate windows, for the same reason.
		--   - any window the plugin declines — an opaque one via
		--     `skip_opaque_windows`, or anything in the glass opt-out rules
		--     further down.
		--
		-- If you ever want this blurring the windows too, the switch is
		-- `manage_window_blur = false` in the glass block — but then both blurs
		-- run on the same pixels, and a blurred backdrop blurred again is not
		-- twice as frosted, it is mud.
		--
		-- The shell is unaffected either way. Layer blur is opt-in per
		-- namespace, and the live namespaces (`quickshell`, `cosmos-island`,
		-- `cosmos-frame`) have no `blur = true` rule — the ones further down
		-- that do are ags-era names matching nothing. The island draws its own
		-- glass in QML.
		blur = {
			enabled = true,
			-- `xray = true` would make the blur sample the wallpaper only and
			-- ignore every window underneath, so a dialog floating over its
			-- parent would show blurred *wallpaper* and lie about what is
			-- behind it. hyprglass has the same switch, off there too.
			xray = false,
			special = false,
			new_optimizations = true,
			size = 10,
			passes = 3,
			brightness = 1,
			noise = 0.05,
			contrast = 0.89,
			vibrancy = 0.5,
			vibrancy_darkness = 0.5,
			-- The four that are the actual point of this block, per the
			-- note above. `ignore_opacity` matters as much: without it the
			-- blurred backdrop is itself faded by the popup's alpha, so a
			-- translucent menu gets a fraction of a blur and most of a
			-- sharp background. It is Hyprland's default, named here
			-- because it is the first thing to check if menus look washed
			-- out rather than frosted.
			popups = true,
			popups_ignorealpha = 0.6,
			input_methods = true,
			input_methods_ignorealpha = 0.8,
			ignore_opacity = true,
		},
		-- Depth, and the whole focus cue now that the glow and the borders
		-- are gone. A window is lit from above and casts onto the desktop:
		-- the focused one sits higher, so its shadow is darker and further
		-- down, and an unfocused one settles back toward the surface.
		--
		-- That is the same information the glow was carrying, said the way a
		-- physical object says it. It needs real numbers to read as depth
		-- though — range 20 at alpha 0x20 is a 12% wash that the eye files
		-- as "slightly dirty edge" rather than "this is above that".
		-- Raised further than before, because there is now something for it to
		-- agree with: the glass has a lit bevel on its top-left edge and a
		-- shadow on the bottom-right one (`bevel_angle = 315` below), which is
		-- a light source at the top left.
		--
		-- `offset` is deliberately absent, so the shadow sits centred under the
		-- window rather than being thrown away from that light. Centred is the
		-- quieter choice and it is the one in force; the stricter one, if the
		-- scene should agree with itself, is `offset = { 6, 10 }` — down and to
		-- the right, away from the top-left light. Named because a centred
		-- shadow under an angled bevel is the kind of thing that looks slightly
		-- wrong without it being obvious why.
		--
		-- The focused window is lifted rather than merely outlined — 56px of
		-- falloff at half opacity is a window sitting well above the desktop,
		-- and the unfocused one at 0x2b is almost resting on it. That
		-- difference *is* the depth cue, and it is the one the glass cannot
		-- draw: the plugin works inside the window's own rectangle and cannot
		-- put anything in the gap around it.
		shadow = {
			enabled = true,
			range = 56,
			render_power = 3,
			color = "rgba(00000080)",
			color_inactive = "rgba(0000002b)",
		},
		-- There was a `glow` block here — an accent-coloured halo bleeding into
		-- the gap around the focused window. Removed, not disabled: it had been
		-- sitting at `enabled = false` for a while, which is dead configuration
		-- that still reads as a live option to anyone scanning the block.
		--
		-- Why it went, so it does not come back by accident: a cyan halo is a
		-- light source that is not in the scene, and it reads as flashy next to
		-- glass that is otherwise behaving like a physical material. The shadow
		-- above says the same thing — this one has focus — using the light that
		-- is already there. `focus_light` in the glass block is the quiet
		-- version of the same cue, lighting the window's own glass edge rather
		-- than the air around it.
		-- Dim
		--
		-- 0.05 was inside the noise floor — it dimmed nothing you could see,
		-- which is part of why the borders were doing all the work alone.
		--
		-- 0.22 was right when an unfocused window was still 0.78 opaque and
		-- the dim was most of what said "not this one". It is too much now:
		-- at `inactive_opacity = 0.60` the glass is already carrying that, and
		-- dimming a sheet of frosted glass by a further fifth stops reading as
		-- distance and starts reading as a window that has gone out.
		--
		-- 0.10 is the amount that still separates two unfocused panes from each
		-- other without being the thing you notice. With the border and the glow
		-- both gone, the recession is three quiet cues adding up to a position in
		-- space — dimmer, glassier, casting less — rather than any one of them
		-- announcing itself, and the glass is much the loudest of the three.
		dim_inactive = true,
		dim_strength = 0.1,
		dim_special = 0.2,
	},
	animations = {
		enabled = true,
	},
	dwindle = {
		preserve_split = true,
		smart_split = false,
		smart_resizing = false,
		-- precise_mouse_move = true,
	},
})

-- ---- Glass -----------------------------------------------------------------
--
-- What the commented-out `decoration:blur` above used to do, done by a plugin
-- that models the window as a **thick convex slab** instead of a blurred
-- rectangle. That difference is the whole reason for it: Hyprland's blur can
-- say "there is something frosted here", and it has no way to say how thick it
-- is, which edge the light is on, or that the edge bends what is behind it.
-- Those three are what the eye reads as a physical object, and they are what
-- this block is spending its settings on.
--
-- Guarded on the plugin being loaded *and* unpaused. Without the guard a
-- Hyprland upgrade that outruns the plugin (see overlays/hyprglass) would turn
-- every line below into an unknown option in `hyprctl configerrors`; with it,
-- the desktop quietly falls back to flat translucency and nothing complains.
--
-- Tuning it live, without a rebuild. Note the setter is `hyprctl eval`
-- and **not** `hyprctl keyword`, which every hyprglass doc reaches for:
-- this host runs the Lua config, and under it keyword answers "keyword
-- can't work with non-legacy parsers. Use eval." for any option at all.
-- Measured, not assumed. Reading and the plugin's own dispatcher are
-- unaffected.
--
--   hyprctl hyprglass status
--   hyprctl eval 'hl.plugin.hyprglass.config({ edge_height = 36 })'
--   hyprctl getoption plugin:hyprglass:chromatic_aberration
--
-- A partial `config` call sets only the options it names, so the line
-- above is a one-option tweak and not a reset of everything else.
-- `hyprctl reload` puts the file's values back.
--
-- **These are globals, not a preset, and that is on purpose.** A preset would
-- be the tidier shape, but the plugin resolves a setting through the preset
-- chain *before* the global value — so anything named in a preset cannot be
-- changed from outside it: the preset wins and the override silently does
-- nothing. As globals they are live-tunable by the `eval` above and
-- `hyprctl getoption` reports what is actually in effect, which is what
-- makes the look adjustable without a rebuild.
--
-- A second *look* — one window class wanting different glass — is still a
-- `hg.preset` plus a `+hyprglass_preset_<name>` tag, and it will override
-- these for that window only. That is the right use of a preset here; the
-- baseline is not.
if hl.plugin.hyprglass then
	local hg = hl.plugin.hyprglass

	hg.config({
		enabled = true,
		default_theme = "dark",

		-- Sets `noblur` on every window it glasses. Left on deliberately
		-- even with Hyprland's blur off: it is also what keeps the plugin
		-- working if that block is ever uncommented, and the cost of the
		-- property is nothing.
		manage_window_blur = true,

		-- An opaque window gets no glass, because glass under an opaque
		-- window is invisible and still costs a sample and a blur. This is
		-- what keeps the effect off the fullscreen, video and game windows
		-- at the bottom of this file without a single tag: they are all
		-- already forced to `opacity = 1.0` there, which is the condition
		-- this tests.
		skip_opaque_windows = true,

		-- Fewer blur passes for an identical result. No reason to be off.
		blur_fold = true,

		-- ---- the slab ------------------------------------------------
		--
		-- `edge_height` is the setting that makes this read as *glass with
		-- a thickness* rather than a blurred hole, and it is the first one
		-- to reach for when tuning. It turns the soft edge into a lens: a
		-- narrow, crisp bend around a flat centre, which is the silhouette
		-- of a slab seen face-on. 0 is the old soft falloff.
		--
		-- This is the setting the colour-splitting depends on. The spectral
		-- fringing from `chromatic_aberration` below shows up *only where the
		-- edge is steep*, so height is what decides whether there is any
		-- rainbow at all — raising the aberration against a shallow edge does
		-- almost nothing, which is the trap worth knowing about here.
		--
		-- 30px is upstream's own recommended band (20-40, hard range 0-60).
		-- This sat at 16 and was wrong for the look: a shallow edge is the
		-- configuration that bends *least*. Note it is deliberately larger
		-- than the 18px `rounding` now rather than matched to it — the bend
		-- runs the full straight edge of the window, not just the corner,
		-- and square corners bend less than straight edges anyway.
		edge_height = 30,

		-- How far in from the edge the bend reaches. In *pixels* rather
		-- than the default fraction-of-the-window so that a terminal and a
		-- tiled browser have the same edge: as a fraction, a wide window
		-- gets a wide bezel and the two stop looking like the same material.
		--
		-- Narrow on purpose, and it works *against* `edge_height`: the same
		-- bend packed into a thinner band is a steeper bend, which is more
		-- fringing. 24px is the top of upstream's recommended 16-24 band, so
		-- there is room to go thinner but not thicker — past about 26 it is a
		-- wide shallow bezel, the shape that shows the effect least. If the
		-- colour split wants to be stronger, lower this before raising
		-- `chromatic_aberration`.
		edge_thickness_px = 24,

		-- The lens edge mirrors what is beside the window. Low: this is the
		-- difference between glass and chrome, and it crosses over fast.
		fresnel_reflection = 0.25,

		-- ---- what the edge does to what is behind it -------------------
		--
		-- `refraction_strength` is how hard the edge bends what is behind it.
		-- 0.6 is upstream's "bends like real glass"; 0.85 is past that on
		-- purpose, because being slightly stronger than physical is what makes
		-- the distortion legible as an effect rather than as a soft edge.
		--
		-- `refraction_spread` and `refraction_flow` **do not apply to the lens
		-- edge** — upstream is explicit about it, and an earlier version of
		-- this comment had it wrong, claiming the 0.45 was what kept the
		-- distortion in the rim. `edge_height` is what does that. Spread only
		-- governs the non-lens refraction, where 0 is a rim with a flat centre
		-- and 1 bends the whole window; it is kept low so that the only thing
		-- bending the middle of the window is `lens_distortion` below. Text
		-- sitting on a lens swims, and the centre is where the content is.
		refraction_strength = 0.85,
		refraction_spread = 0.45,
		refraction_flow = 0.0,

		-- The colour split: the edge bends red, green and blue by different
		-- amounts, so a hard line behind the glass fringes into its
		-- component colours where it crosses the bend. This is the single
		-- most-liked thing about the effect here, so it is turned up rather
		-- than kept tasteful — 0.6 against upstream's 0.5 default, where
		-- this file previously had 0.28 and was *below* default.
		--
		-- It needs two things that are set above: a steep `edge_height`,
		-- which is where the fringing physically happens, and something with
		-- detail behind the glass to split. The second is why `frost` is
		-- worth re-reading if the rainbow seems to come and go — frost blurs
		-- the backdrop only where another window is behind, and a blurred
		-- backdrop has no hard edges left to fringe. Over the wallpaper it
		-- is at full strength; over a text editor it is mostly frosted away.
		chromatic_aberration = 0.6,

		-- A hint of dome in the flat interior. Mostly off for the same
		-- reason `refraction_spread` is low.
		lens_distortion = 0.18,

		-- ---- where the light is ----------------------------------------
		--
		-- One light, at the top left, and every edge cue agrees with it:
		-- the bevel is lit on that side and shadowed on the opposite one,
		-- the specular highlight comes from the same place, and the window
		-- shadow in the decoration block above falls down and to the right
		-- away from it. A scene with two light sources is the single
		-- fastest way to make this look like an effect rather than a
		-- material, which is what the removed cyan glow was doing.
		--
		-- 315° is up-and-left (0 is straight up, clockwise).
		bevel_strength = 0.5,
		bevel_size = 5,
		bevel_angle = 315,
		bevel_shadow = 0.5,
		bevel_tint = 0.1,

		specular_strength = 0.5,
		specular_angle = 315,

		fresnel_strength = 0.4,
		fresnel_tint = 0.35,

		-- The focused window's glass edge, lit the whole way round. This is
		-- a focus cue that costs nothing while focus sits still, and it is
		-- white on purpose: the accent-coloured halo that used to do this
		-- job was removed for being a light source that is not in the
		-- scene, and putting a cyan one back in at the glass edge would be
		-- the same mistake one layer down.
		--
		-- It only shows through what the window leaves translucent, so at
		-- `active_opacity = 0.85` it is a soft edge a few pixels wide rather
		-- than a drawn frame. That is the intended weight: the loud half of
		-- the focus cue is the opacity gap, and this is the quiet half that
		-- replaced the removed glow — the same cue drawn on the window's own
		-- glass edge instead of in the air around it.
		focus_light = 0.8,

		-- ---- the frost -------------------------------------------------
		--
		-- `blur_strength` is deliberately low. The default of 2.0 frosts the
		-- glass everywhere, which hides what is behind it and makes refraction
		-- pointless — there is nothing legible left to bend, and the colour
		-- split has no hard edges to split. At 0.8 the glass is close to clear
		-- over the wallpaper, which is what makes `frost` worth having:
		--
		-- `frost` blurs the glass *only where other windows are behind it*.
		-- A floating terminal stays crisp on an empty desktop and turns
		-- frosted as it slides over a browser, so text behind never fights
		-- text in front. It is the one setting here that is about reading
		-- rather than about looking like glass.
		-- Iterations buy a wider, smoother blur at the same strength rather
		-- than a stronger one, so 5 against a low `blur_strength` is a soft
		-- spread that still lets detail through — which is the combination
		-- the refraction needs.
		blur_strength = 0.8,
		blur_iterations = 5,
		frost = 0.7,
		frost_blur = 2.2,

		-- Grain. Breaks up the banding a wide gaussian leaves on a gradient
		-- wallpaper, and at 0.1 it is twice what Hyprland's own blur uses —
		-- audible enough to read as frosted material rather than as a clean
		-- gradient, which is the point with the blur this low.
		noise_strength = 0.1,

		glass_opacity = 1.0,

		-- ---- tone ------------------------------------------------------
		--
		-- `adaptive_dim` is the contrast setting that matters, and it is
		-- here rather than in the shared block because it is a dark-theme
		-- answer to a dark-theme problem: it pulls down the *bright* areas
		-- behind the glass, so a white page behind an unfocused pane stops
		-- washing out everything in front of it.
		--
		-- Above the 0.4 default because the amount it has to control is set by
		-- the opacities above: an unfocused window is 40% glass and a focused
		-- one 15%, where the defaults assume rather less. This is the setting
		-- that pays for that transparency, so it moves whenever the opacities
		-- do — if text over a bright backdrop starts washing out, this is the
		-- first number to raise, not the opacities to put back.
		--
		-- It cuts both ways, and that is worth knowing before reaching for it:
		-- this dims the *backdrop*, so turning it up far enough makes the glass
		-- read as solid. If a transparency change looks like it did nothing,
		-- check this before assuming the change did not apply.
		--
		-- `vibrancy` is well under the 0.5 the old blur used: that was
		-- compensating for a blur that desaturated everything, and the
		-- plugin's tone mapping does not.
		dark = {
			adaptive_dim = 0.58,
			contrast = 0.92,
			vibrancy = 0.3,
		},
	})
end

-- Curves
hl.curve("expressiveFastSpatial", {
	type = "bezier",
	points = { { 0.42, 1.67 }, { 0.21, 0.90 } },
})
hl.curve("expressiveSlowSpatial", {
	type = "bezier",
	points = { { 0.39, 1.29 }, { 0.35, 0.98 } },
})
hl.curve("expressiveDefaultSpatial", {
	type = "bezier",
	points = { { 0.38, 1.21 }, { 0.22, 1.00 } },
})
hl.curve("emphasizedDecel", {
	type = "bezier",
	points = { { 0.05, 0.7 }, { 0.1, 1 } },
})
hl.curve("emphasizedAccel", {
	type = "bezier",
	points = { { 0.3, 0 }, { 0.8, 0.15 } },
})
hl.curve("standardDecel", {
	type = "bezier",
	points = { { 0, 0 }, { 0, 1 } },
})
hl.curve("menu_decel", {
	type = "bezier",
	points = { { 0.1, 1 }, { 0, 1 } },
})
hl.curve("menu_accel", {
	type = "bezier",
	points = { { 0.52, 0.03 }, { 0.72, 0.08 } },
})
hl.curve("stall", {
	type = "bezier",
	points = { { 1, -0.1 }, { 0.7, 0.85 } },
})
-- Configs
-- windows
hl.animation({
	leaf = "windowsIn",
	enabled = true,
	speed = 3,
	bezier = "emphasizedDecel",
	style = "popin 80%",
})
hl.animation({
	leaf = "fadeIn",
	enabled = true,
	speed = 3,
	bezier = "emphasizedDecel",
})
hl.animation({
	leaf = "windowsOut",
	enabled = true,
	speed = 2,
	bezier = "emphasizedDecel",
	style = "popin 90%",
})
hl.animation({
	leaf = "fadeOut",
	enabled = true,
	speed = 2,
	bezier = "emphasizedDecel",
})
hl.animation({
	leaf = "windowsMove",
	enabled = true,
	speed = 3,
	bezier = "emphasizedDecel",
	style = "slide",
})
hl.animation({
	leaf = "border",
	enabled = true,
	speed = 10,
	bezier = "emphasizedDecel",
})
-- The other half of the focus cue, on the same curve as the border so the
-- dim and the border arrive together and focus moves as one gesture rather
-- than two. A touch slower than the border: `fadeDim` crossing a tiled
-- split at border speed is a visible flash.
--
-- (A `fadeGlow` entry sat here too, animating the glow block that is now
-- gone from the decoration config. Removed with it — an animation for a
-- decoration that is not configured is just a dead leaf.)
hl.animation({
	leaf = "fadeDim",
	enabled = true,
	speed = 7,
	bezier = "emphasizedDecel",
})

-- layers
hl.animation({
	leaf = "layersIn",
	enabled = true,
	speed = 2.7,
	bezier = "emphasizedDecel",
	style = "popin 93%",
})
hl.animation({
	leaf = "layersOut",
	enabled = true,
	speed = 2.4,
	bezier = "menu_accel",
	style = "popin 94%",
})
-- fade
hl.animation({
	leaf = "fadeLayersIn",
	enabled = true,
	speed = 0.5,
	bezier = "menu_decel",
})
hl.animation({
	leaf = "fadeLayersOut",
	enabled = true,
	speed = 2.7,
	bezier = "stall",
})
-- workspaces
hl.animation({
	leaf = "workspaces",
	enabled = true,
	speed = 7,
	bezier = "menu_decel",
	style = "slide",
})
-- specialWorkspace
hl.animation({
	leaf = "specialWorkspaceIn",
	enabled = true,
	speed = 2.8,
	bezier = "emphasizedDecel",
	style = "slidevert",
})
hl.animation({
	leaf = "specialWorkspaceOut",
	enabled = true,
	speed = 1.2,
	bezier = "emphasizedAccel",
	style = "slidevert",
})
-- zoom
hl.animation({
	leaf = "zoomFactor",
	enabled = true,
	speed = 3,
	bezier = "standardDecel",
})

hl.config({
	input = {
		kb_layout = "us",
		numlock_by_default = true,
		repeat_delay = 250,
		repeat_rate = 35,

		follow_mouse = 1,
		off_window_axis_events = 2,

		touchpad = {
			natural_scroll = true,
			disable_while_typing = true,
			clickfinger_behavior = true,
			scroll_factor = 0.7,
		},
	},

	misc = {
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		vrr = 0,
		mouse_move_enables_dpms = true,
		key_press_enables_dpms = true,
		animate_manual_resizes = false,
		animate_mouse_windowdragging = false,
		enable_swallow = false,
		swallow_regex = "(foot|kitty|allacritty|Alacritty|ghostty)",
		on_focus_under_fullscreen = 2,
		allow_session_lock_restore = true,
		session_lock_xray = true,
		initial_workspace_tracking = false,
		focus_on_activate = true,
	},

	binds = {
		scroll_event_delay = 0,
		hide_special_on_workspace_change = true,
	},

	cursor = {
		zoom_factor = 1,
		zoom_rigid = false,
		zoom_disable_aa = true,
		hotspot_padding = 1,
	},

	xwayland = {
		force_zero_scaling = true,
	},
})

-- ######## Window rules ########

-- Disable blur for xwayland context menus
hl.window_rule({ match = { class = "^()$", title = "^()$" }, no_blur = true })

-- There used to be a `no_blur` for `class = ".*"` here, which is to say for
-- every window there is. It was harmless while the windows were all opaque —
-- Hyprland only blurs behind the translucent parts of a window, so with no
-- opacity set there was nothing for it to disable. Now that the decoration
-- block makes every window slightly see-through it was the one line standing
-- between that and glass, and it won: transparency with no blur behind it is
-- just a window you can see your wallpaper through.
--
-- Worth knowing what it now costs, because it is the one setting here that
-- is not free: blur runs at size 10 / 3 passes, and every translucent window
-- is another region of the screen being blurred per frame. `new_optimizations`
-- caches the static background, so the usual case is cheap, but if this ever
-- shows up as heat or dropped frames, `passes` is the dial — 2 looks nearly
-- identical and costs a third less.

-- Floating
hl.window_rule({ match = { title = "^(Open File)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Open File)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Select a File)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Select a File)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Choose wallpaper)(.*)$" }, float = true })
hl.window_rule({
	match = { title = "^(Choose wallpaper)(.*)$" },
	size = { "(monitor_w*0.60)", "(monitor_h*0.65)" },
})
hl.window_rule({ match = { title = "^(Open Folder)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Open Folder)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Select the mod file to import)(.*)$" }, center = true }) -- Gale
hl.window_rule({ match = { title = "^(Select the mod file to import)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Save As)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Save As)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(Library)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(Library)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(File Upload)(.*)$" }, center = true })
hl.window_rule({ match = { title = "^(File Upload)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^(.*)(wants to save)$" }, center = true })
hl.window_rule({ match = { title = "^(.*)(wants to save)$" }, float = true })
hl.window_rule({ match = { title = "^(.*)(wants to open)$" }, center = true })
hl.window_rule({ match = { title = "^(.*)(wants to open)$" }, float = true })
hl.window_rule({ match = { class = "^(blueberry\\.py)$" }, float = true })
hl.window_rule({ match = { class = "^(guifetch)$" }, float = true }) -- FlafyDev/guifetch
hl.window_rule({ match = { class = "^(pavucontrol)$" }, float = true })
hl.window_rule({
	match = { class = "^(pavucontrol)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.45)" },
})
hl.window_rule({ match = { class = "^(pavucontrol)$" }, center = true })
hl.window_rule({ match = { class = "^(org.pulseaudio.pavucontrol)$" }, float = true })
hl.window_rule({
	match = { class = "^(org.pulseaudio.pavucontrol)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.45)" },
})
hl.window_rule({ match = { class = "^(org.pulseaudio.pavucontrol)$" }, center = true })
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, float = true })
hl.window_rule({
	match = { class = "^(nm-connection-editor)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.45)" },
})
hl.window_rule({ match = { class = "^(nm-connection-editor)$" }, center = true })
-- Bluetooth Manager (blueman — `services.blueman.enable` in
-- modules/bluetooth.nix), the Bluetooth half of nm-connection-editor above and
-- sized to match it: both are device lists opened to do one thing and
-- dismissed again, which is a dialog's shape rather than a pane's.
--
-- Measured rather than guessed, because a GTK3 app's Wayland id comes from its
-- *program name* and not from the application id it registers — this window
-- arrives as `blueman-manager`, never as its own `org.blueman.Manager`. The
-- pattern is left open at the end for the rest of the family, which are the
-- same kind of window opened from the same tray menu: `blueman-adapters`,
-- `blueman-services`, and the pairing dialogs `blueman-applet` puts up.
hl.window_rule({ match = { class = "^(blueman-.*)$" }, float = true })
hl.window_rule({
	match = { class = "^(blueman-.*)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.45)" },
})
hl.window_rule({ match = { class = "^(blueman-.*)$" }, center = true })
-- LocalSend. A transfer is a thing you do beside whatever you were working in
-- — pick a file, watch it go, close it — so it floats rather than taking half
-- the layout. `localsend_app` is the app id its own desktop entry declares
-- (StartupWMClass), so there is no wrapper guesswork here.
hl.window_rule({ match = { class = "^(localsend_app)$" }, float = true })
hl.window_rule({
	match = { class = "^(localsend_app)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.55)" },
})
hl.window_rule({ match = { class = "^(localsend_app)$" }, center = true })
hl.window_rule({ match = { class = ".*plasmawindowed.*" }, float = true })
hl.window_rule({ match = { class = "kcm_.*" }, float = true })
hl.window_rule({ match = { class = ".*bluedevilwizard" }, float = true })
hl.window_rule({ match = { title = ".*Welcome" }, float = true })
hl.window_rule({ match = { title = "^(illogical-impulse Settings)$" }, float = true })
hl.window_rule({ match = { title = ".*Shell conflicts.*" }, float = true })
hl.window_rule({ match = { class = "org.freedesktop.impl.portal.desktop.kde" }, float = true })
hl.window_rule({
	match = { class = "org.freedesktop.impl.portal.desktop.kde" },
	size = { "(monitor_w*0.60)", "(monitor_h*0.65)" },
})

-- Move
-- kde-material-you-colors spawns a window when changing dark/light theme. This is to make sure it doesn't interfere at all.
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, float = true })
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, no_initial_focus = true })
hl.window_rule({ match = { class = "^(plasma-changeicons)$" }, move = { 999999, 999999 } })
-- stupid dolphin copy
hl.window_rule({ match = { title = "^(Copying — Dolphin)$" }, move = { 40, 80 } })

-- Tiling
-- Ignore app maximize requests so restored window states do not override tiling.
hl.window_rule({ match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ match = { class = "^dev\\.warp\\.Warp$" }, tile = true })
-- Zotero is a library you read and write in for as long as you are working,
-- which is a pane and not a dialog. It floated at 45% because this file *said
-- so* — a float and a size rule in the Floating block above, both now gone,
-- and that pair is what a `tile` rule added earlier in the file could not beat:
-- rules apply in order and the last match wins, so a tile written before them
-- lost to both.
--
-- Stated here rather than left to the default on purpose. Zotero is
-- Firefox-derived, and the Floating block carries several of Firefox's own
-- window titles — "Library" is its bookmark manager — so the class match that
-- says "this one tiles" belongs after all of them, where it wins whatever a
-- title match decides. (Measured: the main window is class `Zotero`, title
-- `Zotero`, so none of those titles catch it today.) Written down, it also says
-- the tiling is deliberate, so the next float rule for Zotero has to argue with
-- this comment first.
hl.window_rule({ match = { class = "^(Zotero)$" }, tile = true })

-- Picture-in-Picture
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, keep_aspect_ratio = true })
hl.window_rule({
	match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
	move = { "(monitor_w*0.73)", "(monitor_h*0.72)" },
})
hl.window_rule({
	match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
	size = { "(monitor_w*0.25)", "(monitor_h*0.25)" },
})
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, float = true })
hl.window_rule({ match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, pin = true })

-- Screen sharing
hl.window_rule({ match = { title = ".*is sharing (a window|your screen).*" }, float = true })
hl.window_rule({ match = { title = ".*is sharing (a window|your screen).*" }, pin = true })
hl.window_rule({
	match = { title = ".*is sharing (a window|your screen).*" },
	move = { "(monitor_w*.5-window_w*.5)", "(monitor_h-window_h-12)" },
})

-- --- Tearing ---
hl.window_rule({ match = { title = ".*\\.exe" }, immediate = true })
hl.window_rule({ match = { title = ".*minecraft.*" }, immediate = true })
hl.window_rule({ match = { class = "^(steam_app).*" }, immediate = true })

-- --- Glass opt-outs ---
--
-- The same three matches as the tearing rules above, for the same reason:
-- these are windows whose content *is* the picture. Glass is a desktop
-- affordance — it says "there is a desktop behind this" — and a game does
-- not want the desktop showing through it, tinted by it, or dimmed because
-- focus briefly went somewhere else. The blur it would ask for every frame
-- is the exact thing `immediate` exists to avoid.
--
-- `fullscreen_opacity = 1.0` already covers these whenever they are actually
-- fullscreen. This is for the windowed and borderless cases, which is how
-- most of them run under a tiling compositor.
for _, match in ipairs({ { title = ".*\\.exe" }, { title = ".*minecraft.*" }, { class = "^(steam_app).*" } }) do
	hl.window_rule({ match = match, opacity = 1.0 })
	hl.window_rule({ match = match, no_blur = true })
	hl.window_rule({ match = match, no_dim = true })
end

-- Pinned windows, for a reason the glass rules otherwise get backwards.
--
-- Pinning says "keep this one visible while I work on something else", so a
-- pinned window is unfocused nearly all of the time it exists — which is
-- precisely the state the decoration block makes recede. A picture-in-picture
-- video is the case to think about: it was pinned in order to be watched, and
-- it was being faded to 0.78 and dimmed 22% for the crime of not holding the
-- keyboard. The depth cue is right for a pane you will come back to and wrong
-- for one whose whole job is to stay readable in the corner.
--
-- Fully opaque rather than opaque-when-unfocused. A single `opacity` covers
-- both states, and the alternative — translucent while focused, solid when not
-- — would be the only window on screen getting *less* clear as you look at it.
--
-- `no_dim` is here for the same reason it is in the games list above and not
-- because pinning implies it: dim and opacity are two halves of one effect,
-- and taking only the transparency away would leave a pinned video visibly
-- greyed the moment focus moved, which is the complaint this is answering.
hl.window_rule({ match = { pin = 1 }, opacity = 1.0 })
hl.window_rule({ match = { pin = 1 }, no_dim = true })

-- Tiled windows used to have `no_shadow` here, which is to say the common
-- case had no shadow: nothing under the pane, no contact with the wallpaper,
-- and so nothing saying the window sits *above* the desktop rather than
-- being painted onto it. That is what made them read as flat rectangles, and
-- it is why the glow had to be so loud — it was substituting light for depth.
--
-- Worth knowing if this ever comes back: a shadow is a decoration object,
-- attached when the window is mapped. Flipping the rule at runtime does
-- nothing to windows that are already open, and a later `no_shadow = false`
-- rule does not override an earlier `true` — the only way to not have it is
-- to not write it.

-- ######## Workspace rules ########
hl.workspace_rule({ workspace = "special:special", gaps_out = 30 })
-- Try to keep the scratchpad around even when empty; specials may retain
-- windows when toggled off regardless
hl.workspace_rule({ workspace = "special:scratchpad" })

-- Keep the bound workspaces (the Super+<i> focus loop above) alive even
-- when they're empty, so they always exist for the workspace indicator
for i = 1, 10 do
	hl.workspace_rule({ workspace = i, persistent = true })
end

-- ######## Layer rules ########
hl.layer_rule({ match = { namespace = ".*" }, xray = true })
hl.layer_rule({ match = { namespace = "walker" }, no_anim = true })
hl.layer_rule({ match = { namespace = "selection" }, no_anim = true })
hl.layer_rule({ match = { namespace = "overview" }, no_anim = true })
hl.layer_rule({ match = { namespace = "anyrun" }, no_anim = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, no_anim = true })
hl.layer_rule({ match = { namespace = "osk" }, no_anim = true })
hl.layer_rule({ match = { namespace = "hyprpicker" }, no_anim = true })

hl.layer_rule({ match = { namespace = "noanim" }, no_anim = true })
hl.layer_rule({ match = { namespace = "gtk-layer-shell" }, blur = true })
hl.layer_rule({ match = { namespace = "gtk-layer-shell" }, ignore_alpha = 0 })
hl.layer_rule({ match = { namespace = "launcher" }, blur = true })
hl.layer_rule({ match = { namespace = "launcher" }, ignore_alpha = 0.5 })
hl.layer_rule({ match = { namespace = "notifications" }, blur = true })
hl.layer_rule({ match = { namespace = "notifications" }, ignore_alpha = 0.69 })
hl.layer_rule({ match = { namespace = "logout_dialog" }, blur = true }) -- wlogout

-- ags
hl.layer_rule({ match = { namespace = "sideleft.*" }, animation = "slide left" })
hl.layer_rule({ match = { namespace = "sideright.*" }, animation = "slide right" })
hl.layer_rule({ match = { namespace = "session[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "bar[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "bar[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "barcorner.*" }, blur = true })
hl.layer_rule({ match = { namespace = "barcorner.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "dock[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "dock[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "indicator.*" }, blur = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "overview[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "overview[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "cheatsheet[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "cheatsheet[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "sideright[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "sideright[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "sideleft[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "sideleft[0-9]*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "indicator.*" }, blur = true })
hl.layer_rule({ match = { namespace = "indicator.*" }, ignore_alpha = 0.6 })
hl.layer_rule({ match = { namespace = "osk[0-9]*" }, blur = true })
hl.layer_rule({ match = { namespace = "osk[0-9]*" }, ignore_alpha = 0.6 })

-- Launchers need to be FAST
hl.layer_rule({ match = { namespace = "gtk4-layer-shell" }, no_anim = true })

hl.layer_rule({ match = { namespace = "cosmos-frame" }, no_anim = true })
