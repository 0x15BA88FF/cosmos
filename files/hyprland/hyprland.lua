-- Variables
terminal = "ghostty"
browser = "zen"
fileManager = "nautilus"
notes = "obsidian"
volumeMixer = "pavucontrol"

-- Exec
hl.on("hyprland.start", function()
	hl.exec_cmd("quickshell")
	hl.exec_cmd("systemctl --user start hyprland-session.target")
end)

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
hl.bind(mainMod .. " + SHIFT + R", action("capture.video.record"), { description = "Capture: Screen recording start/stop" })
-- `recorder toggleAudio` and not `actions run audio.start`: that node carries
-- `shown: !RecorderService.audioRecording`, so while a recording runs it is
-- hidden and `run` declines it — the key started a recording and then could not
-- stop one. The screen recording's node *is* a real toggle, so it stays an
-- action.
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("quickshell ipc call recorder toggleAudio"), { description = "Capture: Audio recording start/stop" })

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
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("quickshell ipc call actions open power"), { description = "Power: Menu" })
hl.bind(mainMod .. " + SHIFT + Escape", action("power.lock"), { description = "Power: Lock" })
hl.bind(mainMod .. " + CTRL + Escape", action("power.suspend"), { description = "Power: Suspend" })

hl.bind(mainMod .. " + CTRL + SHIFT + Q", action("power.logout"), { description = "Power: Log out" })
hl.bind(mainMod .. " + CTRL + SHIFT + R", action("power.reboot"), { description = "Power: Reboot" })
hl.bind(mainMod .. " + CTRL + SHIFT + P", action("power.shutdown"), { description = "Power: Shut down" })

-- Bound for completeness and expected to fail on this machine: the only swap
-- here is zram (modules/power.nix) and hibernation needs somewhere persistent
-- to write the image, so systemd refuses. The catalogue says the same thing in
-- its own comment. A host with real swap needs nothing changed.
hl.bind(mainMod .. " + CTRL + SHIFT + B", action("power.hibernate"), { description = "Power: Hibernate (needs real swap)" })

-- ---- input devices --------------------------------------------------------
--
-- **Super+Shift+T is the way back from a disabled touchpad**, which is the
-- whole reason it is bound rather than left to the panel: switching off the
-- pointer you would use to switch it on again is a trap, and the keyboard is
-- the escape hatch. A shell restart also re-enables both, since neither flag is
-- persisted.
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("quickshell ipc call input-devices toggleTouchpad"), { description = "Input: Touchpad on/off" })
hl.bind(mainMod .. " + CTRL + T", hl.dsp.exec_cmd("quickshell ipc call input-devices toggleScreenInput"), { description = "Input: Touchscreen on/off" })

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

		border_size = 1,

		col = {
			active_border = "rgba(0DB7D455)",
			inactive_border = "rgba(31313600)",
		},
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

		blur = {
			enabled = true,
			xray = true,
			special = false,
			new_optimizations = true,
			size = 10,
			passes = 3,
			brightness = 1,
			noise = 0.05,
			contrast = 0.89,
			vibrancy = 0.5,
			vibrancy_darkness = 0.5,
			popups = false,
			popups_ignorealpha = 0.6,
			input_methods = true,
			input_methods_ignorealpha = 0.8,
		},
		shadow = {
			enabled = true,
			range = 20,
			offset = { 0, 2 },
			render_power = 4,
			color = "rgba(00000020)",
		},
		-- Dim
		dim_inactive = true,
		dim_strength = 0.05,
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

-- Disable blur for every window
hl.window_rule({ match = { class = ".*" }, no_blur = true })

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
hl.window_rule({ match = { class = "^(Zotero)$" }, float = true })
hl.window_rule({
	match = { class = "^(Zotero)$" },
	size = { "(monitor_w*0.45)", "(monitor_h*0.45)" },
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

-- No shadow for tiled windows
hl.window_rule({ match = { float = 0 }, no_shadow = true })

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

hl.layer_rule({ match = { namespace = "cosmos-wallpaper-picker" }, no_anim = true })

hl.layer_rule({ match = { namespace = "cosmos-power-menu" }, no_anim = true })

hl.layer_rule({ match = { namespace = "cosmos-frame" }, no_anim = true })
