import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

Item {
    id: root

    readonly property int size: 24
    readonly property int groupGap: 10

    // Which submenu is open; "" is the main row. Lives in IslandService so
    // it resets when the island hides, like the tray toggle. While a
    // recording runs, the island is on the recording view itself
    readonly property string sub: {
        if (IslandService.recordingView !== "")
            return IslandService.recordingView;
        return IslandService.actionsSub;
    }

    // This view renders session state; it does not own any. Power-profile
    // state lives in TogglesService and the capture session in
    // RecorderService, which also owns the rule that a running recording
    // defaults the island to that recording's view.
    //
    // It used to own all of it, with comments acknowledging the state belonged
    // in services (DI-016). Two reasons it had to move: a view was driving
    // global island state from a property handler, and a view can be unloaded
    // — a running recording would have lost its state with it.
    readonly property string powerProfile: TogglesService.powerProfile
    readonly property string powerModeName: TogglesService.powerProfileName

    readonly property bool recording: RecorderService.screenRecording
    readonly property string videoMode: RecorderService.videoMode
    readonly property bool videoMic: RecorderService.videoMic
    readonly property bool videoCam: RecorderService.videoCam
    readonly property int screenshotDelay: RecorderService.screenshotDelay
    readonly property int videoDelay: RecorderService.videoDelay
    readonly property bool audioRecording: RecorderService.audioRecording
    readonly property bool audioPaused: RecorderService.audioPaused

    implicitWidth: content.width
    implicitHeight: size
    clip: true

    // Timer control: one cycling button showing the armed delay; off shows
    // as a dim "off" label, armed delays as a solid circle with the value
    component TimerButton: Item {
        id: timerBtn

        // Current delay in seconds; 0 is off
        property int delay: 0

        signal advanced()

        implicitWidth: 24
        implicitHeight: 24

        scale: timerArea.pressed ? 0.85 : 1
        Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: timerBtn.delay > 0 ? Config.foregroundColor : Qt.alpha(Config.foregroundColor, 0.15)
            Behavior on color { ColorAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard } }
        }

        Text {
            anchors.centerIn: parent
            font.pixelSize: timerBtn.delay > 0 ? 10 : 8
            font.bold: true
            color: timerBtn.delay > 0 ? Config.backgroundColor : Config.foregroundColor
            text: timerBtn.delay > 0 ? timerBtn.delay + "s" : "off"
        }

        MouseArea {
            id: timerArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: timerBtn.advanced()
        }

        Tooltip {
            text: timerBtn.delay > 0 ? "Timer: " + timerBtn.delay + "s" : "Timer: off"
        }
    }

    Item {
        id: content

        width: root.sub === "power" ? powerRow.width
             : root.sub === "performance" ? performanceRow.width
             : root.sub === "screenshot" ? screenshotRow.width
             : root.sub === "video" ? videoRow.width
             : root.sub === "audio" ? audioRow.width
             : root.sub === "capture" ? captureRow.width
             : mainRow.width
        height: root.size

        Behavior on width { NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard } }

        // Main row: categories on the left, quick toggles on the right
        Row {
            id: mainRow
            visible: root.sub === ""
            spacing: 4

            IconButton {
                icon: "power"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "power";
                }

                Tooltip { text: "Power" }
            }

            IconButton {
                icon: "camera"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "capture";
                }

                Tooltip { text: "Capture" }
            }

            // Audio recording: placeholder until its service exists
            IconButton {
                icon: "mic"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "audio";
                }

                Tooltip { text: "Audio recording" }
            }

            // Speech to text: opens the held speech view while a session
            // runs; the transcript is shown there
            IconButton {
                icon: IslandService.heldOpen ? "square" : "speech"

                onClicked: {
                    IslandService.interact();
                    if (IslandService.heldOpen)
                        IslandService.stopSpeech();
                    else
                        IslandService.startSpeech();
                }

                Tooltip {
                    text: IslandService.heldOpen ? "Stop speech to text"
                        : "Speech to text"
                }
            }

            // Wallpaper: placeholder until the picker exists
            IconButton {
                icon: "image"

                onClicked: IslandService.interact()

                Tooltip { text: "Wallpaper" }
            }

            // Performance mode: opens the profile submenu instead of
            // toggling, since the profile has three states
            IconButton {
                icon: "zap"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "performance";
                }

                // The tooltip names the mode that is currently active
                Tooltip { text: "Performance mode: " + root.powerModeName }
            }

            // Divider between categories and toggles
            Item {
                width: root.groupGap
                height: root.size

                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: 12
                    radius: 1
                    color: Qt.alpha(Config.foregroundColor, 0.35)
                }
            }

            // Screen input reaches the screen as well as windows (touch on
            // touch-first laptops); placeholder state until a device
            // service wires it up
            ToggleButton {
                icon: "monitor"

                active: InputDevicesService.screenInput

                onClicked: {
                    IslandService.interact();
                    InputDevicesService.screenInput = !InputDevicesService.screenInput;
                }

                Tooltip { text: "Screen input" }
            }

            // Touchpad stays on (or off, on laptops with one); placeholder
            // state until a device service wires it up
            ToggleButton {
                icon: "touchpad"

                active: InputDevicesService.touchpad

                onClicked: {
                    IslandService.interact();
                    InputDevicesService.touchpad = !InputDevicesService.touchpad;
                }

                Tooltip { text: "Touchpad" }
            }

            // DND is the only toggle wired for now; it already has state
            // in NotificationService
            ToggleButton {
                icon: "moon"

                active: NotificationService.dnd

                onClicked: {
                    IslandService.interact();
                    NotificationService.dnd = !NotificationService.dnd;
                }

                Tooltip { text: "Do not disturb" }
            }

            ToggleButton {
                icon: "sunset"

                active: TogglesService.nightLight

                onClicked: {
                    IslandService.interact();
                    TogglesService.toggleNightLight();
                }

                Tooltip { text: "Night light" }
            }

            ToggleButton {
                icon: "coffee"

                active: TogglesService.alwaysAwake

                onClicked: {
                    IslandService.interact();
                    TogglesService.toggleAlwaysAwake();
                }

                Tooltip { text: "Always awake" }
            }

            // Light/dark theme: placeholder until the theme service exists
            ToggleButton {
                icon: "sun-moon"

                active: TogglesService.darkTheme

                onClicked: {
                    IslandService.interact();
                    TogglesService.toggleDarkTheme();
                }

                Tooltip { text: "Dark mode" }
            }

            // Kanata keyboard remapper: toggles the system unit through the
            // polkit rule from the kanata module, so a gaming session can
            // drop the tap-hold remapping without sudo
            ToggleButton {
                icon: "keyboard"

                active: KanataService.active

                onClicked: {
                    IslandService.interact();
                    KanataService.toggle();
                }

                Tooltip { text: "Kanata" }
            }

            // Gaming mode: the button only changes the shared state in
            // GamingModeService. The mode alert watches that state, so a
            // toggle from Steam or IPC pops the same card as a click here
            ToggleButton {
                icon: "gamepad"

                active: GamingModeService.active

                onClicked: {
                    IslandService.interact();
                    GamingModeService.toggle();
                }

                Tooltip { text: "Gaming mode" }
            }
        }

        // Performance submenu: the three power-profile modes; picking one
        // highlights it, the active profile shows its tint until a profile
        // service owns the state
        Row {
            id: performanceRow
            visible: root.sub === "performance"
            spacing: 4

            ToggleButton {
                icon: "leaf"

                active: root.powerProfile === "savings"

                onClicked: {
                    IslandService.interact();
                    TogglesService.powerProfile = "savings";
                }

                Tooltip { text: "Power saver" }
            }

            ToggleButton {
                icon: "scale"

                active: root.powerProfile === "balanced"

                onClicked: {
                    IslandService.interact();
                    TogglesService.powerProfile = "balanced";
                }

                Tooltip { text: "Balanced" }
            }

            ToggleButton {
                icon: "zap"

                active: root.powerProfile === "performance"

                onClicked: {
                    IslandService.interact();
                    TogglesService.powerProfile = "performance";
                }

                Tooltip { text: "Performance" }
            }
        }

        // Power submenu: lock and suspend act on a click, everything else
        // confirms through a press-and-hold ring
        Row {
            id: powerRow
            visible: root.sub === "power"
            spacing: 4

            IconButton {
                icon: "lock"

                onClicked: IslandService.interact()

                Tooltip { text: "Lock" }
            }

            IconButton {
                icon: "pause"

                onClicked: IslandService.interact()

                Tooltip { text: "Suspend" }
            }

            // Logout, hibernate, reboot and shutdown are hold-to-confirm
            HoldToConfirmButton {
                icon: "log-out"

                onPressStarted: IslandService.interact()
                onHeld: {
                    // Placeholder until wired to hyprctl
                }

                Tooltip { text: "Log out" }
            }

            HoldToConfirmButton {
                icon: "monitor-pause"

                onPressStarted: IslandService.interact()
                onHeld: {
                    // Placeholder until wired to systemctl
                }

                Tooltip { text: "Hibernate" }
            }

            HoldToConfirmButton {
                icon: "rotate-ccw"

                onPressStarted: IslandService.interact()
                onHeld: {
                    // Placeholder until wired to systemctl
                }

                Tooltip { text: "Reboot" }
            }

            HoldToConfirmButton {
                icon: "power"

                onPressStarted: IslandService.interact()
                onHeld: {
                    // Placeholder until wired to systemctl
                }

                Tooltip { text: "Shut down" }
            }
        }

        // Capture submenu: entry points into the screenshot and video
        // submenus, plus the color picker
        Row {
            id: captureRow
            visible: root.sub === "capture"
            spacing: 4

            IconButton {
                icon: "camera"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "screenshot";
                }

                Tooltip { text: "Screenshot" }
            }

            IconButton {
                icon: "video"

                onClicked: {
                    IslandService.interact();
                    IslandService.actionsSub = "video";
                }

                Tooltip { text: "Screen recording" }
            }

            IconButton {
                icon: "pipette"

                onClicked: IslandService.interact()

                Tooltip { text: "Color picker" }
            }
        }

        // Screenshot submenu: mode buttons capture immediately once armed
        // (placeholders until the capture service exists), and the timer
        // arms a countdown
        Row {
            id: screenshotRow
            visible: root.sub === "screenshot"
            spacing: 4

            IconButton {
                icon: "crop"

                onClicked: IslandService.interact()

                Tooltip { text: "Screenshot region" }
            }

            IconButton {
                icon: "fullscreen"

                onClicked: IslandService.interact()

                Tooltip { text: "Screenshot fullscreen" }
            }

            IconButton {
                icon: "app-window-mac"

                onClicked: IslandService.interact()

                Tooltip { text: "Screenshot window" }
            }

            TimerButton {
                delay: root.screenshotDelay
                onAdvanced: {
                    IslandService.interact();
                    RecorderService.screenshotDelay = root.screenshotDelay === 0 ? 3
                        : root.screenshotDelay === 3 ? 5
                        : root.screenshotDelay === 5 ? 10 : 0;
                }
            }
        }

        // Video submenu: mode buttons select the record area, the timer arms
        // a countdown, mic and webcam toggle what gets captured, and the
        // record button starts and stops based on state
        Row {
            id: videoRow
            visible: root.sub === "video"
            spacing: 4

            // Record button: the stop state is a red square, like a real
            // stop button
            IconButton {
                icon: root.recording ? "square" : "video"

                buttonColor: root.recording ? Config.dangerColor
                    : Qt.alpha(Config.foregroundColor, 0.15)

                onClicked: {
                    IslandService.interact();
                    RecorderService.screenRecording = !RecorderService.screenRecording;
                }

                Tooltip {
                    text: root.recording ? "Stop recording" : "Start recording"
                }
            }

            ToggleButton {
                icon: "crop"

                active: root.videoMode === "region"

                onClicked: {
                    IslandService.interact();
                    RecorderService.videoMode = "region";
                }

                Tooltip { text: "Record region" }
            }

            ToggleButton {
                icon: "fullscreen"

                active: root.videoMode === "fullscreen"

                onClicked: {
                    IslandService.interact();
                    RecorderService.videoMode = "fullscreen";
                }

                Tooltip { text: "Record fullscreen" }
            }

            ToggleButton {
                icon: "app-window-mac"

                active: root.videoMode === "window"

                onClicked: {
                    IslandService.interact();
                    RecorderService.videoMode = "window";
                }

                Tooltip { text: "Record window" }
            }

            TimerButton {
                delay: root.videoDelay
                onAdvanced: {
                    IslandService.interact();
                    RecorderService.videoDelay = root.videoDelay === 0 ? 3
                        : root.videoDelay === 3 ? 5
                        : root.videoDelay === 5 ? 10 : 0;
                }
            }

            // Mic capture while recording
            ToggleButton {
                icon: "mic"

                active: root.videoMic

                onClicked: {
                    IslandService.interact();
                    RecorderService.videoMic = !RecorderService.videoMic;
                }

                Tooltip { text: "Record microphone" }
            }

            // Webcam capture while recording; reuses the camera glyph until
            // a dedicated webcam icon exists
            ToggleButton {
                icon: "camera"

                active: root.videoCam

                onClicked: {
                    IslandService.interact();
                    RecorderService.videoCam = !RecorderService.videoCam;
                }

                Tooltip { text: "Record webcam" }
            }
        }

        // Audio submenu: the mic button starts a recording; once started it
        // swaps out for stop and pause (pause holds its active tint while
        // paused). Waves and elapsed time come later
        Row {
            id: audioRow
            visible: root.sub === "audio"
            spacing: 4

            IconButton {
                visible: !root.audioRecording
                icon: "mic"

                onClicked: {
                    IslandService.interact();
                    RecorderService.audioRecording = true;
                    RecorderService.audioPaused = false;
                }

                Tooltip { text: "Start recording" }
            }

            IconButton {
                visible: root.audioRecording
                icon: "square"
                buttonColor: Config.dangerColor

                onClicked: {
                    IslandService.interact();
                    RecorderService.audioRecording = false;
                    RecorderService.audioPaused = false;
                }

                Tooltip { text: "Stop recording" }
            }

            ToggleButton {
                visible: root.audioRecording
                icon: "pause"

                active: root.audioPaused

                onClicked: {
                    IslandService.interact();
                    RecorderService.audioPaused = !RecorderService.audioPaused;
                }

                Tooltip {
                    text: root.audioPaused ? "Resume recording" : "Pause recording"
                }
            }
        }
    }
}
