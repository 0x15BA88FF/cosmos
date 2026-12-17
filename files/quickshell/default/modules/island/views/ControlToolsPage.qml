import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre's **Tools** page: the seven things you *ask the machine to
// do*, as tiles.
//
// A screenshot, a screen recording, an audio recording, OCR, the colour picker,
// dictation, the assistant. Seven slots of eight, which leaves one for the next
// one.
//
// **It is the same grid the settings pages are**, and that is the point of this
// shape. The page has been three things now and each attempt was right about
// something:
//
//  - Tiles mixed into one paged settings grid. The tile was right; the mixing
//    was not — the five things reached for most often sat on pages two and
//    three, a scroll away from a panel that had just opened.
//  - Six 28px circles in the panel's header. Always in the same place, which
//    fixed the hunting, and a circle can say a glyph is lit and nothing else.
//  - A page of full-width rows. Each row said its name, what it was set to and
//    whether it was running — all true, and it made this one page the only part
//    of the panel with a layout of its own.
//
// So: a *category* of its own (which the first attempt lacked), in the panel's
// one control shape (which the third abandoned). A tile already says what a
// control is called and what it is doing, already carries a chevron for a level
// behind it, and already splits "the body acts, the chevron opens" — which is
// the entire vocabulary this page needs.
//
// **What it costs is the long readout**, and that is a real trade rather than a
// free win: a tile has 81px for each of its two lines once a chevron's column
// is reserved, where a row had 190. "Region, window or screen" does not fit and
// is not here; the status says what the next press will *do* ("Region",
// "Region · 3s", "Recording"), and the full picture — where the file goes,
// whether the mic is armed — is in the tooltip and in the group behind the
// chevron.
//
// Every label here is measured with FontMetrics before it is chosen, and the
// chevron being centred (ControlToggle) is what re-measured them: 81px is why
// the video tile says "Record" rather than "Record screen" (85.1) or "Screen
// recording" (102), and why "Record audio" at 78.4 survived by 2.6px.
//
// **Every tile's body does the action and every chevron opens its level**, which
// is the one rule the rows had and this keeps. It renders service state and owns
// none of it: the recordings are RecorderService's, dictation is a session
// IslandService holds, OCR and the picker are run by catalogue id, and which
// group is open is ControlService's.
Item {
    id: root

    // As tall as the grid's own rows, so the panel ends under the last tile
    // — see the note on ControlTileGrid.implicitHeight for what that replaced.
    implicitHeight: grid.implicitHeight

    // ---- what each tile is doing ------------------------------------------
    //
    // Short by construction, and the short form is chosen rather than truncated
    // — the chevron tiles have 66px, so a status is at most two words and a
    // separator. What a row used to spell out now lives in the tooltip, which is
    // where a detail you read once belongs.

    readonly property string screenshotStatus: {
        if (!ToolsService.has("grim"))
            return "Unavailable";
        if (RecorderService.screenshotMode === "region"
                && !ToolsService.has("slurp"))
            return "No slurp";

        // A shot takes time whenever there is a timer on it, and the tile is
        // the only thing on screen while it runs — the island has dismissed
        // itself to get out of the picture. Saying so is what keeps a 5s
        // countdown from looking like a button that did nothing.
        if (RecorderService.screenshotBusy)
            return "Taking…";

        return RecorderService.screenshotModeName
            + (RecorderService.screenshotDelay > 0
                ? " · " + RecorderService.screenshotDelay + "s" : "");
    }

    readonly property string videoStatus: {
        if (!ToolsService.has("wf-recorder"))
            return "Unavailable";
        if (RecorderService.screenRecording)
            return "Recording";

        return RecorderService.videoModeName
            + (RecorderService.videoDelay > 0
                ? " · " + RecorderService.videoDelay + "s" : "");
    }

    readonly property string audioStatus: {
        if (!ToolsService.has("pw-record"))
            return "Unavailable";
        if (RecorderService.audioPaused)
            return "Paused";
        if (RecorderService.audioRecording)
            return "Recording";
        return "Off";
    }

    readonly property bool ocrReady: ToolsService.has("tesseract")
        && ToolsService.has("grim") && ToolsService.has("slurp")

    ControlTileGrid {
        id: grid

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        // A shot in the chosen area, with the three areas and the timer behind
        // the chevron. The area used to be the only thing this control offered,
        // because the circle it was could not print which one it would use.
        ControlToggle {
            x: grid.cellX(0); y: grid.cellY(0)
            width: grid.cellWidth

            icon: "camera"
            label: "Screenshot"
            status: root.screenshotStatus
            interactive: ToolsService.has("grim")

            hasMore: true
            expanded: ControlService.group === "capture.screenshot"

            // Through the catalogue rather than straight at the service, and
            // not for tidiness: `capture.screenshot.shoot` is this exact call
            // and carries `dismiss`, so routing through it is what takes the
            // island out of the frame before grim fires. Calling the service
            // directly photographed the panel that asked for the photograph.
            onActivated: ActionsService.run("capture.screenshot.shoot")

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
        // are settings behind it. Red while it runs, which is the one accent in
        // this panel that means "something is being captured right now".
        ControlToggle {
            x: grid.cellX(1); y: grid.cellY(1)
            width: grid.cellWidth

            icon: RecorderService.screenRecording ? "square" : "video"
            label: "Record"
            status: root.videoStatus
            active: RecorderService.screenRecording
            activeColor: Config.dangerColor
            interactive: ToolsService.has("wf-recorder")

            hasMore: true
            expanded: ControlService.group === "capture.video"

            // Same as the screenshot tile above: the node is this call plus
            // `dismiss`.
            onActivated: ActionsService.run("capture.video.record")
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
        ControlToggle {
            x: grid.cellX(2); y: grid.cellY(2)
            width: grid.cellWidth

            icon: RecorderService.audioRecording ? "square" : "mic"
            label: "Record audio"
            status: root.audioStatus
            active: RecorderService.audioRecording
            activeColor: Config.dangerColor
            interactive: ToolsService.has("pw-record")

            hasMore: true
            expanded: ControlService.group === "audio"

            onActivated: {
                if (RecorderService.audioRecording)
                    RecorderService.stopAudio();
                else
                    RecorderService.startAudio();
            }

            onOptions: ControlService.toggleGroup("audio")

            Tooltip {
                text: RecorderService.audioRecording
                    ? "Stop recording · ~/Audio/recordings"
                    : "Record audio · ~/Audio/recordings"
            }
        }

        // Text off the screen. Beside the colour picker rather than under
        // Screenshot, because the two are the same shape — pick a region, get
        // one thing on the clipboard — where a screenshot's product is a file
        // you keep.
        ControlToggle {
            x: grid.cellX(3); y: grid.cellY(3)
            width: grid.cellWidth

            icon: "scan-text"
            label: "OCR"
            status: !root.ocrReady ? "Unavailable"
                : RecorderService.clipBusy ? "Reading…" : "To clipboard"
            interactive: root.ocrReady

            onActivated: ActionsService.run("capture.ocr")

            Tooltip { content: ocrTip }

            Component {
                id: ocrTip

                TooltipRows {
                    title: "OCR"
                    accent: Qt.alpha(Config.foregroundColor, 0.85)
                    minContentWidth: 150

                    rows: [
                        { k: "Reads", v: "A region you pick" },
                        { k: "Goes to", v: "The clipboard" },
                        { k: "Needs", v: root.ocrReady
                            ? "grim, slurp, tesseract"
                            : "tesseract is not installed" }
                    ]
                }
            }
        }

        // One thing, once, and nothing behind it — so no chevron, which is this
        // page's way of saying exactly that. Run by id rather than by repeating
        // the command here, which is the catalogue's whole point: the hyprpicker
        // invocation is written down in one place.
        ControlToggle {
            x: grid.cellX(4); y: grid.cellY(4)
            width: grid.cellWidth

            icon: "pipette"
            label: "Colour picker"
            status: ToolsService.has("hyprpicker")
                ? "To clipboard" : "Unavailable"
            interactive: ToolsService.has("hyprpicker")

            onActivated: ActionsService.run("capture.picker")

            Tooltip { text: "Pick a colour to the clipboard" }
        }

        // Dictation is a start/stop like the recordings. The transcript does not
        // appear here or anywhere in the island: it appears at the cursor, on
        // the dictation overlay (modules/dictation), which is also where it is
        // clicked to be pasted. So this tile only ever says whether a session is
        // running — the state, not the content.
        ControlToggle {
            x: grid.cellX(5); y: grid.cellY(5)
            width: grid.cellWidth

            icon: DictationService.listening ? "square" : "speech"
            label: "Dictation"
            status: DictationService.listening ? "Listening" : "Off"
            active: DictationService.listening
            activeColor: Config.dangerColor

            onActivated: ActionsService.run("speech")

            Tooltip {
                text: DictationService.listening
                    ? "Stop dictating"
                    : "Dictate into the focused window"
            }
        }

        // The assistant, which is a *surface* rather than an action: it takes
        // the island to its own view the way the clock readout does, so there is
        // no catalogue node behind it and nothing for a group to hold.
        //
        // Its chevron and its body go to the same place, which is this page's
        // third signal: there is a level behind this, and either half reaches
        // it. The view says for itself that nothing is answering yet — the
        // honest thing, and the reason this tile is live rather than dimmed. A
        // dim tile means "not now", and this is "not built".
        ControlToggle {
            x: grid.cellX(6); y: grid.cellY(6)
            width: grid.cellWidth

            icon: "ai"
            label: "Assistant"
            status: "Not built yet"

            hasMore: true

            onActivated: IslandService.openAgent()
            onOptions: IslandService.openAgent()

            Tooltip { text: "AI assistant · nothing is answering yet" }
        }
    }
}
