pragma Singleton

import Quickshell
import QtQuick

import "../config"

// Every action the shell offers, as one tree.
//
// **This is the file you edit to add an action.** A node here shows up in the
// control centre, in the launcher's actions mode and on the `actions` IPC at
// once, because all three read this tree rather than listing actions of their
// own. Nothing else in the shell names an individual action.
//
// It used to be three dozen hand-written buttons in ActionsView, each repeating
// `IslandService.interact()`, each submenu a `Row` with a `visible:` gate, and
// the whole set reachable from exactly one place. The reason to pull it apart
// was not the duplication — RULES.md L1 is explicit that deduplication is not a
// goal — it was that a second consumer already existed: LauncherService has
// declared an `actions` mode since before any of this, and had no catalogue to
// fill it from.
//
// Three rules keep this file honest:
//
//  1. **No state.** A node describes an action and calls a service. The state a
//     toggle reads belongs to the service that owns the thing being toggled
//     (R-E1), so reloading this file loses nothing.
//  2. **No navigation.** Expanding a group, calling `interact()`, and
//     remembering what is open belong to ActionsService and ControlService. A
//     node does not know it is on screen.
//  3. **Say when something cannot work.** `ready: false` draws an action dim
//     and swallows its click. A button that looks live and silently does
//     nothing is the thing this whole change set is against, and most of what
//     was wrong with the old row.
Singleton {
    id: root

    // The main row. Its children are what the island shows when no submenu is
    // open; everything else hangs off them.
    readonly property IslandAction tree: mainRow

    IslandAction {
        id: mainRow

        // The root is not addressable: "" is the empty navigation path, which
        // already means "the main row".
        actionId: ""
        kind: "submenu"
        label: "Actions"

        // ---- groups ------------------------------------------------------

        IslandAction {
            actionId: "power"
            kind: "submenu"
            icon: "power"
            label: "Power"
            hint: "Lock, suspend, reboot, shut down"

            IslandAction {
                actionId: "power.lock"
                dismiss: true
                icon: "lock"
                label: "Lock"
                hint: "Lock the screen"

                // The shell's own lock — `files/quickshell/lock`, a second
                // Quickshell *configuration* rather than another program — and
                // the same command both idle daemons run (modules/hyprland.nix,
                // modules/sway.nix). It speaks ext-session-lock-v1, so this one
                // line is the lock on either compositor.
                //
                // `-n` is the guard, and it is the same guard as before by a
                // better route: it exits immediately when a lock is already up,
                // which is what `pidof hyprlock ||` was doing by hand. This
                // action was the last thing in the repo still reaching for
                // hyprlock, so pressing Lock in the control centre brought up
                // the old locker while every other route brought up this one.
                //
                // No `ready:` gate any more. `ToolsService.has("hyprlock")` was
                // right while this shelled out to another program; the lock is
                // part of this repo now and runs on the binary already running
                // this shell, so there is nothing left that could be absent.
                onTriggered: CommandService.run(Config.lockCommand)
            }

            IslandAction {
                actionId: "power.suspend"
                dismiss: true
                icon: "pause"
                label: "Suspend"
                hint: "Sleep to RAM"

                onTriggered: CommandService.run("systemctl suspend")
            }

            // Logging out, hibernating, rebooting and shutting down all throw
            // away unsaved work, so each is a press-and-hold rather than a
            // click. The hold is the confirmation; there is no dialog.
            IslandAction {
                actionId: "power.logout"
                dismiss: true
                kind: "confirm"
                icon: "log-out"
                label: "Log out"
                hint: "End the Hyprland session"

                onTriggered: CommandService.run("hyprctl dispatch exit")
            }

            IslandAction {
                actionId: "power.hibernate"
                dismiss: true
                kind: "confirm"
                icon: "monitor-pause"
                label: "Hibernate"

                // Honest caveat: this machine's only swap is zram
                // (modules/power.nix), and hibernation needs somewhere
                // persistent to write the image — systemd will refuse. Left
                // enabled rather than dimmed because the answer belongs to the
                // host's disk layout, not to the shell, and a host with real
                // swap would need nothing changed here.
                onTriggered: CommandService.run("systemctl hibernate")
            }

            IslandAction {
                actionId: "power.reboot"
                dismiss: true
                kind: "confirm"
                icon: "rotate-ccw"
                label: "Reboot"

                onTriggered: CommandService.run("systemctl reboot")
            }

            IslandAction {
                actionId: "power.shutdown"
                dismiss: true
                kind: "confirm"
                icon: "power"
                label: "Shut down"

                onTriggered: CommandService.run("systemctl poweroff")
            }
        }

        IslandAction {
            actionId: "capture"
            kind: "submenu"
            icon: "camera"
            label: "Capture"
            hint: "Screenshots, recordings, colour picker"

            // The screenshot, now shaped exactly like the recording below it:
            // one thing that takes the picture, and the area and the timer as
            // settings behind it.
            //
            // It was three immediate shots and a timer, because the control
            // centre's way in was a circle that could not say which area it
            // would use — so the group had to be the choice itself. The Tools
            // row can say it ("Region · 3s"), which is what lets the choice
            // become a setting and the row's body become the shot. Nothing
            // asymmetric is left between a screenshot and a recording.
            IslandAction {
                actionId: "capture.screenshot"
                kind: "submenu"
                icon: "camera"
                label: "Screenshot"
                hint: "Region, fullscreen or window"

                // The Tools row is this action, so the group behind that row
                // must not draw a second copy of it — see IslandAction.onRow.
                // It is still the node the launcher's actions mode and
                // `actions run capture.screenshot.shoot` reach for.
                IslandAction {
                    actionId: "capture.screenshot.shoot"
                    dismiss: true
                    onRow: false
                    icon: "camera"
                    label: "Screenshot"
                    hint: "Take one in the chosen area"
                    tooltip: "Screenshot: " + RecorderService.screenshotModeName
                    ready: ToolsService.has("grim")

                    onTriggered: RecorderService.takeScreenshot(
                        RecorderService.screenshotMode)
                }

                IslandAction {
                    actionId: "capture.screenshot.region"
                    listed: false
                    kind: "toggle"
                    icon: "crop"
                    label: "Shoot region"
                    hint: "Pick an area with slurp"
                    active: RecorderService.screenshotMode === "region"
                    ready: ToolsService.has("slurp")

                    onTriggered: RecorderService.screenshotMode = "region"
                }

                IslandAction {
                    actionId: "capture.screenshot.fullscreen"
                    listed: false
                    kind: "toggle"
                    icon: "fullscreen"
                    label: "Shoot fullscreen"
                    active: RecorderService.screenshotMode === "fullscreen"

                    onTriggered: RecorderService.screenshotMode = "fullscreen"
                }

                IslandAction {
                    actionId: "capture.screenshot.window"
                    listed: false
                    kind: "toggle"
                    icon: "app-window-mac"
                    label: "Shoot window"
                    hint: "The focused window only"
                    active: RecorderService.screenshotMode === "window"

                    onTriggered: RecorderService.screenshotMode = "window"
                }

                IslandAction {
                    actionId: "capture.screenshot.delay"
                    listed: false
                    kind: "cycle"
                    icon: "timer"
                    label: "Screenshot timer"
                    values: [0, 3, 5, 10]
                    value: RecorderService.screenshotDelay
                    valueText: seconds => seconds > 0 ? seconds + "s" : "off"
                    tooltip: RecorderService.screenshotDelay > 0
                        ? "Timer: " + RecorderService.screenshotDelay + "s"
                        : "Timer: off"

                    onCycled: seconds => RecorderService.screenshotDelay = seconds
                }
            }

            IslandAction {
                actionId: "capture.video"
                kind: "submenu"
                icon: "video"
                label: "Screen recording"

                // A button rather than a toggle: a running recording is a red
                // square, which is what a stop button looks like everywhere
                // else, and not a lit video glyph.
                IslandAction {
                    actionId: "capture.video.record"
                    dismiss: true
                    // The Screen recording tile is this button, so the group
                    // behind that tile must not draw a second copy of it — see
                    // IslandAction.onRow. It still names its glyph, because the
                    // launcher lists this node by name.
                    onRow: false
                    icon: "video"
                    activeIcon: "square"
                    accentColor: Config.dangerColor
                    active: RecorderService.screenRecording
                    label: "Screen recording"
                    hint: "Record the screen with wf-recorder"
                    tooltip: RecorderService.screenRecording
                        ? "Stop recording" : "Start recording"
                    ready: ToolsService.has("wf-recorder")

                    onTriggered: RecorderService.toggleVideo()
                }

                IslandAction {
                    actionId: "capture.video.region"
                    listed: false
                    kind: "toggle"
                    icon: "crop"
                    label: "Record region"
                    active: RecorderService.videoMode === "region"

                    onTriggered: RecorderService.videoMode = "region"
                }

                IslandAction {
                    actionId: "capture.video.fullscreen"
                    listed: false
                    kind: "toggle"
                    icon: "fullscreen"
                    label: "Record fullscreen"
                    active: RecorderService.videoMode === "fullscreen"

                    onTriggered: RecorderService.videoMode = "fullscreen"
                }

                IslandAction {
                    actionId: "capture.video.window"
                    listed: false
                    kind: "toggle"
                    icon: "app-window-mac"
                    label: "Record window"
                    active: RecorderService.videoMode === "window"

                    onTriggered: RecorderService.videoMode = "window"
                }

                IslandAction {
                    actionId: "capture.video.delay"
                    listed: false
                    kind: "cycle"
                    icon: "timer"
                    label: "Recording timer"
                    values: [0, 3, 5, 10]
                    value: RecorderService.videoDelay
                    valueText: seconds => seconds > 0 ? seconds + "s" : "off"
                    tooltip: RecorderService.videoDelay > 0
                        ? "Timer: " + RecorderService.videoDelay + "s"
                        : "Timer: off"

                    onCycled: seconds => RecorderService.videoDelay = seconds
                }

                IslandAction {
                    actionId: "capture.video.mic"
                    listed: false
                    kind: "toggle"
                    icon: "mic"
                    label: "Record microphone"
                    active: RecorderService.videoMic

                    onTriggered: RecorderService.videoMic = !RecorderService.videoMic
                }

                // Reuses the camera glyph until a webcam icon exists. Dim
                // because nothing consumes the flag: wf-recorder captures one
                // source, so an overlay needs a second capture composited in,
                // which does not exist yet.
                IslandAction {
                    actionId: "capture.video.camera"
                    listed: false
                    kind: "toggle"
                    icon: "camera"
                    label: "Record webcam"
                    active: RecorderService.videoCam
                    ready: false

                    onTriggered: RecorderService.videoCam = !RecorderService.videoCam
                }
            }

            // Text off the screen: pick a region, read it, and the words are on
            // the clipboard.
            //
            // The same shape as the colour picker — a region, one result, the
            // clipboard — which is why it lives beside it rather than under
            // Screenshot. A screenshot's product is a file you keep; this one's
            // is a string you are about to paste, and the region is a means
            // rather than the point.
            //
            // `-` for tesseract's output path writes to stdout, so nothing is
            // left on disk: the PNG goes to a temp file that the pipeline
            // deletes, and only the text survives. `--dpi 96` is the screen's
            // own density, which tesseract otherwise guesses at and warns
            // about; psm 6 says "a block of text", which is what a screenshot
            // of a paragraph is.
            IslandAction {
                actionId: "capture.ocr"
                dismiss: true
                onRow: false
                icon: "scan-text"
                label: "OCR"
                hint: "Read text off the screen to the clipboard"
                ready: ToolsService.has("tesseract")
                    && ToolsService.has("grim") && ToolsService.has("slurp")

                // Through RecorderService rather than CommandService, which
                // detaches and so could never say whether any of this worked:
                // the product is the clipboard, and a cancelled slurp used to
                // be indistinguishable from a paragraph that would not read.
                // The region is taken on its own line for the same reason the
                // screenshot takes it that way — it is the only place slurp's
                // exit status still exists.
                onTriggered: RecorderService.runClip("ocr",
                    'f="$(mktemp --suffix=.png)"\n'
                    + 'trap \'rm -f "$f"\' EXIT\n'
                    + 'g="$(slurp)" || exit ' + RecorderService.cancelCode + '\n'
                    + 'grim -g "$g" "$f" || exit 1\n'
                    + 'text="$(tesseract "$f" - --dpi 96 --psm 6 2>/dev/null)"\n'
                    + '[ -n "$text" ] || exit 1\n'
                    + 'printf %s "$text" | wl-copy')
            }

            IslandAction {
                actionId: "capture.picker"
                dismiss: true
                onRow: false
                icon: "pipette"
                label: "Colour picker"
                hint: "Pick a colour to the clipboard"
                ready: ToolsService.has("hyprpicker")

                // -a puts the value straight on the clipboard, which is the
                // only reason to pick a colour off the screen. hyprpicker
                // exits non-zero when it is dismissed without a pick, which is
                // a cancel rather than a failure.
                onTriggered: RecorderService.runClip("picker",
                    'hyprpicker -a || exit ' + RecorderService.cancelCode)
            }
        }

        IslandAction {
            actionId: "audio"
            kind: "submenu"
            icon: "mic"
            label: "Audio recording"
            hint: "Record from the default input"

            IslandAction {
                actionId: "audio.start"
                icon: "mic"
                label: "Start recording"
                hint: "Record audio to ~/Audio/recordings"
                shown: !RecorderService.audioRecording
                ready: ToolsService.has("pw-record")

                onTriggered: RecorderService.startAudio()
            }

            IslandAction {
                actionId: "audio.stop"
                icon: "square"
                accentColor: Config.dangerColor
                active: true
                label: "Stop recording"
                shown: RecorderService.audioRecording

                onTriggered: RecorderService.stopAudio()
            }

            IslandAction {
                actionId: "audio.pause"
                listed: false
                kind: "toggle"
                icon: "pause"
                label: "Pause recording"
                tooltip: RecorderService.audioPaused
                    ? "Resume recording" : "Pause recording"
                active: RecorderService.audioPaused
                shown: RecorderService.audioRecording

                onTriggered: RecorderService.toggleAudioPaused()
            }
        }

        // Dictation: one button that starts a session and stops the one
        // running.
        //
        // The transcript used to appear on the island's own speech view, which
        // the session held open. It appears at the cursor now — see
        // modules/dictation — and the island's view, its slot and the
        // `heldOpen` state that drove them are gone rather than left sitting
        // there unreached. The island was the wrong place for this: you dictate
        // *into* something, and the island is at the top of the screen looking
        // away from whatever that is, so the transcript and the window it was
        // going into were never in view at the same time.
        //
        // Labelled for the word people use. It was "Speech to text", which is
        // what the feature is called and not what anyone types to find it —
        // `keywords` keeps that name working as a search term.
        IslandAction {
            actionId: "speech"
            dismiss: true
            onRow: false
            icon: "speech"
            activeIcon: "square"
            label: "Dictation"
            hint: "Dictate into the focused window"
            keywords: "dictate speech to text transcribe transcription voice stt"
            active: DictationService.listening
            tooltip: DictationService.listening
                ? "Stop dictating" : "Dictate into the focused window"

            onTriggered: DictationService.toggle()
        }

        // The power profile. Off the row — the Power mode tile in the control
        // centre cycles the three, and its chevron opens this group when you
        // want to pick one by name rather than step past two to reach it. Kept
        // here because this is still what the launcher's actions mode and
        // `actions run performance.balanced` address, and the tile reads and
        // writes the same TogglesService either way.
        IslandAction {
            actionId: "performance"
            onRow: false
            kind: "submenu"
            icon: "zap"
            label: "Performance mode"
            hint: "Power saver, balanced, performance"

            // Names the mode that is active, not the submenu it opens — the
            // tooltip is the only place the current profile shows while the
            // row is closed.
            tooltip: "Performance mode: " + TogglesService.powerProfileName

            IslandAction {
                actionId: "performance.savings"
                kind: "toggle"
                icon: "leaf"
                label: "Power saver"
                active: TogglesService.powerProfile === "savings"

                onTriggered: TogglesService.setPowerProfile("savings")
            }

            IslandAction {
                actionId: "performance.balanced"
                kind: "toggle"
                icon: "scale"
                label: "Balanced"
                active: TogglesService.powerProfile === "balanced"

                onTriggered: TogglesService.setPowerProfile("balanced")
            }

            IslandAction {
                actionId: "performance.performance"
                kind: "toggle"
                icon: "zap"
                label: "Performance"
                active: TogglesService.powerProfile === "performance"

                // Dimmed rather than hidden when the firmware offers no
                // performance profile: the mode exists, this machine cannot
                // take it, and power-profiles-daemon would refuse the write.
                ready: TogglesService.hasPerformanceProfile

                onTriggered: TogglesService.setPowerProfile("performance")
            }
        }

        // ---- quick toggles ------------------------------------------------
        //
        // These live in the control centre, as tiles on one of its two settings
        // pages — one control per piece of state, in the place a person goes
        // looking for a setting. So every one of them carries `onRow: false`:
        // the node stays, keeps its id, and stays runnable from the launcher's
        // actions mode or `actions run <id>`, but nothing in the panel draws a
        // second copy of a control a tile already is.
        //
        // The island's actions row is gone entirely, and so is the view it lived
        // on. What is still *drawn* from this tree is the second level of that
        // panel: the Power group behind the header's one button, the screenshot
        // and recording options behind their Tools tiles, the three power
        // profiles behind theirs, and the input group below.

        // The input devices, as one group behind one tile.
        //
        // They were two tiles of their own on the grid's last page, and that is
        // the clearest example of what this panel's page budget is for: two
        // controls, each taking a slot a working setting could have had, each
        // saying "No backend yet". One tile that says it once, over a group
        // holding both, costs a page slot instead of two and reads as one
        // subject rather than two unrelated dead switches.
        //
        // They apply for real now: InputDevicesService turns them into
        // compositor calls — `hl.config{ input = { touchdevice = … } }` for the
        // touchscreen, which is global and readable back, and
        // `hl.device{ name = …, enabled = … }` per device for the touchpad,
        // which is neither. Its note records why those are two different doors
        // and what was measured to find them. Each node is `ready` only when the
        // hardware is actually present, so a desktop sees a dim row rather than
        // a switch for a touchpad it does not have.
        IslandAction {
            actionId: "input"
            kind: "submenu"
            icon: "touchpad"
            label: "Input devices"
            hint: "Touchpad and screen input"

            IslandAction {
                actionId: "touchpad"
                kind: "toggle"
                icon: "touchpad"
                label: "Touchpad"
                hint: "Turn the touchpad off"
                active: InputDevicesService.touchpad

                // Dim when this machine has no touchpad, which is the honest
                // reading of a laptop control on a desktop — and not the same
                // as the "no backend yet" it used to say, which was true of the
                // shell rather than of the hardware.
                ready: InputDevicesService.hasTouchpad

                onTriggered: InputDevicesService.toggleTouchpad()
            }

            IslandAction {
                actionId: "screen-input"
                kind: "toggle"
                icon: "monitor"
                label: "Screen input"
                hint: "Turn the touchscreen off"
                active: InputDevicesService.screenInput
                ready: InputDevicesService.hasTouchscreen

                onTriggered: InputDevicesService.toggleScreenInput()
            }
        }

        // ---- the radios ---------------------------------------------------
        //
        // The Connect page's tiles as actions. They were the one category the
        // catalogue did not cover: every other control in the panel had a node
        // behind it, so "turn Wi-Fi off" was the one thing you could do with the
        // pointer and not by name.
        //
        // All `onRow: false` — the page draws them as tiles, and a group
        // restating them would be a second copy of one piece of state.
        //
        // Routed through RadioService rather than NetworkService and
        // BluetoothService directly, for the reason the tiles are: switching a
        // radio *on* is also the gesture that cancels airplane mode, and that
        // rule belongs to whoever performs the gesture.
        IslandAction {
            actionId: "wifi"
            onRow: false
            kind: "toggle"
            icon: "wifi"
            activeIcon: "wifi"
            label: "Wi-Fi"
            hint: "Turn the wireless radio on or off"
            active: NetworkService.wifiEnabled
            ready: NetworkService.wifiPresent
            tooltip: !NetworkService.wifiPresent ? "Wi-Fi: no adapter"
                : NetworkService.activeSsid !== ""
                    ? "Wi-Fi: " + NetworkService.activeSsid
                    : NetworkService.wifiEnabled ? "Wi-Fi: not connected" : "Wi-Fi: off"

            onTriggered: RadioService.toggleWifi()
        }

        IslandAction {
            actionId: "bluetooth"
            onRow: false
            kind: "toggle"
            icon: "bluetooth"
            activeIcon: "bluetooth"
            label: "Bluetooth"
            hint: "Turn the Bluetooth adapter on or off"
            active: BluetoothService.enabled
            ready: BluetoothService.adapterPresent

            onTriggered: RadioService.toggleBluetooth()
        }

        // Airplane mode switches the other two off and remembers what they
        // were, which is why it is RadioService's own state and not derived
        // from both radios being down — see the note there.
        IslandAction {
            actionId: "airplane"
            onRow: false
            kind: "toggle"
            icon: "plane"
            label: "Airplane mode"
            hint: "Switch every radio off"
            active: RadioService.active
            ready: RadioService.available

            onTriggered: RadioService.toggle()
        }

        IslandAction {
            actionId: "hotspot"
            onRow: false
            kind: "toggle"
            icon: "radio-tower"
            label: "Hotspot"
            hint: "Share this connection over Wi-Fi"
            active: NetworkService.hotspotActive

            // Needs a Wi-Fi interface to run on, and nmcli needs a name for
            // it — so "available" is "we resolved an interface", which is also
            // exactly the condition under which the nmcli call is worth making.
            ready: NetworkService.wifiPresent
                && NetworkService.hotspotDevice !== ""

            onTriggered: NetworkService.toggleHotspot()
        }

        // ---- the mutes ----------------------------------------------------
        //
        // The two buttons beside the volume and microphone sliders. Bound to
        // keys by the compositor already (XF86AudioMute, XF86AudioMicMute),
        // which is the argument for having them here too rather than against
        // it: a laptop without those keys has no other way to reach them by
        // name, and the launcher is where you look for a thing you cannot find.
        //
        // Active means *muted* — lit when the mute is engaged, which is what a
        // mute control means by on, and the opposite way round from the radios
        // above. The two questions are different and each reads for its own
        // answer.
        IslandAction {
            actionId: "mute"
            onRow: false
            kind: "toggle"
            icon: "volume-2"
            activeIcon: "volume-x"
            label: "Mute output"
            hint: "Silence the default output"
            active: VolumeService.sinkMuted
            ready: VolumeService.sinkReady

            onTriggered: VolumeService.toggleMuted()
        }

        IslandAction {
            actionId: "mic-mute"
            onRow: false
            kind: "toggle"
            icon: "mic"
            activeIcon: "mic-off"
            label: "Mute microphone"
            hint: "Silence the default input"
            active: VolumeService.sourceMuted
            ready: VolumeService.sourceReady

            onTriggered: VolumeService.toggleSourceMuted()
        }

        IslandAction {
            actionId: "dnd"
            onRow: false
            kind: "toggle"
            icon: "moon"
            label: "Do not disturb"
            hint: "Hold back notification toasts"
            active: NotificationService.dnd

            onTriggered: NotificationService.dnd = !NotificationService.dnd
        }

        IslandAction {
            actionId: "night-light"
            onRow: false
            kind: "toggle"
            icon: "sunset"
            label: "Night light"
            hint: "Warm the screen to "
                + TogglesService.nightLightTemperature + "K"
            active: TogglesService.nightLight
            ready: ToolsService.has("hyprsunset")

            onTriggered: TogglesService.toggleNightLight()
        }

        IslandAction {
            actionId: "always-awake"
            onRow: false
            kind: "toggle"
            icon: "coffee"
            label: "Always awake"
            hint: "Block idle locking and sleep"
            active: TogglesService.alwaysAwake
            ready: ToolsService.has("systemd-inhibit")

            onTriggered: TogglesService.toggleAlwaysAwake()
        }

        IslandAction {
            actionId: "lid-awake"
            onRow: false
            kind: "toggle"
            icon: "lid-closed"
            label: "Closed lid"
            hint: "Keep running when the lid shuts"
            active: TogglesService.lidAwake
            ready: ToolsService.has("systemd-inhibit")

            onTriggered: TogglesService.toggleLidAwake()
        }

        // **There is no theme node here, deliberately.**
        //
        // There were three hardcoded ones once; they became a single node that
        // opened the launcher's theme mode, and now that is gone too. An entry
        // in the actions mode whose whole behaviour is "leave the actions mode
        // and enter a different one" is a signpost occupying a slot, and the
        // mode it points at is a key away: Super+' goes straight there, the
        // same as every other launcher mode (files/hyprland/hyprland.lua).
        //
        // The themes stay reachable three ways without it — Super+', the "'"
        // prefix typed into the launcher, and `ipc call theme set <id>` for a
        // keybind that wants one directly.

        // Tailscale. The tooltip carries the detail because "connected" on its
        // own cannot be told apart from a toggle that is lying: which tailnet
        // name this machine has, how many peers are up, and which exit node is
        // carrying the traffic.
        IslandAction {
            actionId: "tailscale"
            onRow: false
            kind: "toggle"
            icon: "tailscale"
            label: "Tailscale"
            hint: "Connect to the tailnet"
            active: TailscaleService.connected

            // Three different reasons it cannot be clicked, and the tooltip
            // names which: no daemon, nobody logged in, or this user is not the
            // operator tailscaled will take orders from.
            ready: TailscaleService.available
                && !TailscaleService.needsLogin
                && !TailscaleService.denied

            tooltip: {
                if (!ToolsService.has("tailscale"))
                    return "Tailscale: not installed";
                if (!TailscaleService.available)
                    return "Tailscale: daemon not running";
                if (TailscaleService.needsLogin)
                    return "Tailscale: not logged in";

                // Two different operator problems, and they are fixed
                // differently: nobody is the operator (set one), or somebody
                // else is (this user will never be able to toggle it).
                if (TailscaleService.denied)
                    return TailscaleService.operatorUser === ""
                        ? "Tailscale: not permitted (no operator set)"
                        : "Tailscale: not permitted (operator is "
                            + TailscaleService.operatorUser + ")";

                if (!TailscaleService.connected)
                    return TailscaleService.lastError !== ""
                        ? "Tailscale: " + TailscaleService.lastError
                        : "Tailscale: disconnected";

                const where = TailscaleService.exitNode !== ""
                    ? " via " + TailscaleService.exitNode : "";

                return "Tailscale: " + TailscaleService.hostname
                    + " · " + TailscaleService.peersOnline + " peers online"
                    + where;
            }

            onTriggered: TailscaleService.toggle()
        }

        IslandAction {
            actionId: "kanata"
            onRow: false
            kind: "toggle"
            icon: "keyboard"
            label: "Kanata"
            hint: "Tap-hold keyboard remapping"
            active: KanataService.active

            onTriggered: KanataService.toggle()
        }

        // Only ever changes the shared state. The mode alert watches that
        // state, so a toggle from Steam or from the IPC pops the same card as a
        // click here.
        IslandAction {
            actionId: "gaming"
            onRow: false
            kind: "toggle"
            icon: "gamepad"
            label: "Gaming mode"
            active: GamingModeService.active

            onTriggered: GamingModeService.toggle()
        }
    }
}
