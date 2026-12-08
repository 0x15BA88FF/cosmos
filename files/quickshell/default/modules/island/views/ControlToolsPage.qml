import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre's **Tools** page: the six things you *ask the machine to
// do*, one row each.
//
// A screenshot, a screen recording, an audio recording, the colour picker,
// dictation, the assistant. **This page is the answer to where the actions go**,
// and the question has now been asked twice.
//
// They were tiles on the settings grid first, mixed in among the radios: 19
// tiles over three pages, with the five things reached for most often sitting on
// pages two and three, a scroll away from a panel that had just opened. So they
// became a run of six 28px circles in the panel's header — always in the same
// place, never paged away, and that much was right. What was wrong is that a
// circle can say a glyph is lit and nothing else: six monochrome discs whose
// only readout was a tooltip you had to go and hover, three of them with a
// second level hidden behind a right click nothing advertised, one of them a
// start/stop and one of them a way to a whole other surface — four different
// kinds of control wearing one shape.
//
// A page of rows says all of it in the open. The name, what it is set to or
// doing, and a chevron where there is a level behind it. And an action is not a
// setting — you ask for it once and it is over, where a setting is something you
// come back to read — so it is a page of its own rather than eight more slots in
// the grid.
//
// **Every row's body does the action and every chevron opens its level.** That is
// the one rule, and the rows are written to make it true: the screenshot got a
// mode (RecorderService.screenshotMode) precisely so its body has a shot to take,
// which is what it was missing when it was the one circle that opened its options
// on a left click while the two beside it started recordings.
//
// It renders service state and owns none of it. The recordings are
// RecorderService's, dictation is a session IslandService holds, the picker is
// run by catalogue id, and which group is open is ControlService's.
Item {
    id: root

    implicitHeight: Config.controlPageHeight

    // ---- what each row is doing -------------------------------------------
    //
    // These are the lines that could not exist while the actions were circles,
    // and they are the whole reason for the shape. Measured against the row's
    // ~190px for text rather than a tile's ~80: "Region, window or screen" came
    // to 141px at 11px and would have elided to "Region, wi…" on a tile, which
    // is why that readout went to a tooltip and why the tooltip was the wrong
    // home for it.

    readonly property string screenshotStatus: {
        if (!ToolsService.has("grim"))
            return "grim not installed";
        if (RecorderService.screenshotMode === "region"
                && !ToolsService.has("slurp"))
            return "slurp not installed";

        const timer = RecorderService.screenshotDelay > 0
            ? " · " + RecorderService.screenshotDelay + "s" : "";

        return RecorderService.screenshotModeName + timer;
    }

    readonly property string videoStatus: {
        if (!ToolsService.has("wf-recorder"))
            return "wf-recorder not installed";
        if (RecorderService.screenRecording)
            return "Recording · " + RecorderService.videoModeName;

        const timer = RecorderService.videoDelay > 0
            ? " · " + RecorderService.videoDelay + "s" : "";

        return RecorderService.videoModeName + timer
            + (RecorderService.videoMic ? " · mic" : "");
    }

    readonly property string audioStatus: {
        if (!ToolsService.has("pw-record"))
            return "pw-record not installed";
        if (RecorderService.audioPaused)
            return "Paused";
        if (RecorderService.audioRecording)
            return "Recording";
        return "From the default input";
    }

    Column {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.controlToolRowSpacing

        // A shot in the chosen area, with the three areas and the timer behind
        // the chevron. The area used to be the only thing this control offered,
        // because the circle it was could not print which one it would use.
        ControlToolRow {
            width: parent.width

            icon: "camera"
            label: "Screenshot"
            status: root.screenshotStatus
            interactive: ToolsService.has("grim")

            hasMore: true
            moreOpen: ControlService.group === "capture.screenshot"

            onActivated: RecorderService.takeScreenshot(
                RecorderService.screenshotMode)

            onOptions: ControlService.toggleGroup("capture.screenshot")

            Tooltip { content: screenshotTip }

            Component {
                id: screenshotTip

                TooltipRows {
                    title: "Screenshot"
                    accent: Qt.alpha(Config.foregroundColor, 0.85)
                    minContentWidth: 150

                    rows: [
                        { k: "Area", v: RecorderService.screenshotModeName },
                        { k: "Timer", v: RecorderService.screenshotDelay > 0
                            ? RecorderService.screenshotDelay + "s" : "Off" },
                        { k: "Goes to", v: "~/Pictures and the clipboard" },
                        { k: "Chevron", v: "Area and timer" }
                    ]
                }
            }
        }

        // The recording, where the body *is* the start/stop: that is the thing
        // you reach for, and the area, the timer, the microphone and the webcam
        // are settings behind it.
        ControlToolRow {
            width: parent.width

            icon: "video"
            activeIcon: "square"
            label: "Screen recording"
            status: root.videoStatus
            running: RecorderService.screenRecording
            interactive: ToolsService.has("wf-recorder")

            hasMore: true
            moreOpen: ControlService.group === "capture.video"

            onActivated: RecorderService.toggleVideo()
            onOptions: ControlService.toggleGroup("capture.video")

            Tooltip { content: videoTip }

            Component {
                id: videoTip

                TooltipRows {
                    title: RecorderService.screenRecording
                        ? "Stop recording" : "Record screen"
                    accent: RecorderService.screenRecording
                        ? Config.dangerColor
                        : Qt.alpha(Config.foregroundColor, 0.85)
                    minContentWidth: 150

                    rows: [
                        { k: "Area", v: RecorderService.videoModeName },
                        { k: "Timer", v: RecorderService.videoDelay > 0
                            ? RecorderService.videoDelay + "s" : "Off" },
                        { k: "Microphone", v: RecorderService.videoMic
                            ? "On" : "Off" },
                        { k: "Goes to", v: "~/Videos" },
                        { k: "Chevron", v: "Area, timer, microphone" }
                    ]
                }
            }
        }

        // Audio on its own, because it records the default input and not the
        // screen — and its options are where pausing lives, which a screen
        // recording has no equivalent of.
        ControlToolRow {
            width: parent.width

            icon: "mic"
            activeIcon: "square"
            label: "Audio recording"
            status: root.audioStatus
            running: RecorderService.audioRecording
            interactive: ToolsService.has("pw-record")

            hasMore: true
            moreOpen: ControlService.group === "audio"

            onActivated: {
                if (RecorderService.audioRecording)
                    RecorderService.stopAudio();
                else
                    RecorderService.startAudio();
            }

            onOptions: ControlService.toggleGroup("audio")

            Tooltip {
                text: RecorderService.audioRecording
                    ? "Stop recording · ~/Recordings"
                    : "Record audio · ~/Recordings"
            }
        }

        // One thing, once, and nothing behind it — so no chevron, which is this
        // page's way of saying exactly that. Run by id rather than by repeating
        // the command here, which is the catalogue's whole point: the hyprpicker
        // invocation is written down in one place.
        ControlToolRow {
            width: parent.width

            icon: "pipette"
            label: "Colour picker"
            status: ToolsService.has("hyprpicker")
                ? "Pick a colour to the clipboard" : "hyprpicker not installed"
            interactive: ToolsService.has("hyprpicker")

            onActivated: ActionsService.run("capture.picker")
        }

        // Dictation holds the island open on its own view while it runs, so this
        // is a start/stop like the recordings — and that view is the one place a
        // transcript can appear.
        ControlToolRow {
            width: parent.width

            icon: "speech"
            activeIcon: "square"
            label: "Dictation"
            status: IslandService.heldOpen
                ? "Listening" : "Type into the focused window"
            running: IslandService.heldOpen

            onActivated: ActionsService.run("speech")
        }

        // The assistant, which is a *surface* rather than an action: it takes
        // the island to its own view the way the clock readout does, so there is
        // no catalogue node behind it and nothing for a group to hold.
        //
        // It carries a chevron with no divider, which is this page's third
        // signal: there is a level behind this row, and both halves of it go
        // there. The view says for itself that nothing is answering yet — the
        // honest thing, and the reason this row is live rather than dimmed. A
        // dim row means "not now", and this is "not built".
        ControlToolRow {
            width: parent.width

            icon: "ai"
            label: "Assistant"
            status: "Not answering yet"

            hasMore: true
            split: false

            onActivated: IslandService.openAgent()
            onOptions: IslandService.openAgent()

            Tooltip { text: "AI assistant" }
        }
    }
}
