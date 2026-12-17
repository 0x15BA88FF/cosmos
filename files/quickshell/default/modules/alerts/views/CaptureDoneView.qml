import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// What became of the last capture: the screenshot that saved, the recording
// that stopped, the region that was abandoned, the tool that is not installed.
//
// **This is the only place any of them says anything.** A capture is the one
// kind of action in the shell with no lasting trace in the UI — a toggle leaves
// its control lit, a volume change leaves the slider where you put it, but a
// screenshot leaves the island exactly as it found it. The capture tiles report
// a session *in progress* (red while recording, the elapsed readout, the
// island's home view) and nothing at all about how it ended, so a grim that is
// not installed and a shot that worked perfectly looked the same from here.
//
// Which is why this reports every outcome and not only the bad ones. "It
// worked" is the thing a capture most needs to say: the file is somewhere you
// are not looking, and the alternative is going to the file manager to find out
// whether the button did anything.
//
// It is distinct from ScreenCaptureView, which watches what *other* clients are
// capturing off the pipewire graph. This one is the island's own session —
// RecorderService's — and is pushed from the signal rather than from a property
// handler, because two identical screenshots in a row are two events worth
// confirming and a property change would only see one.
Item {
    id: root

    property string kind: ""
    property string outcome: ""
    property string path: ""
    property string detail: ""

    // Cancelling is not an error and not news: you are the one who pressed
    // Escape, so the card says it quietly and briefly rather than in the colour
    // reserved for things that went wrong.
    readonly property bool failed: root.outcome === "failed"
    readonly property bool cancelled: root.outcome === "cancelled"

    readonly property string title: {
        if (root.kind === "screenshot")
            return "Screenshot";
        if (root.kind === "video")
            return "Screen recording";
        if (root.kind === "audio")
            return "Audio recording";
        if (root.kind === "ocr")
            return "OCR";
        if (root.kind === "picker")
            return "Colour picker";

        return "Capture";
    }

    readonly property string glyph: {
        if (root.kind === "screenshot")
            return "camera";
        if (root.kind === "video")
            return "video";
        if (root.kind === "audio")
            return "mic";
        if (root.kind === "ocr")
            return "scan-text";
        if (root.kind === "picker")
            return "pipette";

        return "camera";
    }

    // The right half of the card. A saved capture names the directory rather
    // than the full path: the filename is a timestamp nobody reads, and the
    // question a confirmation answers is "where do I go to find it".
    readonly property string body: {
        if (root.failed)
            return root.detail !== "" ? root.detail : "Failed";
        if (root.cancelled)
            return "Cancelled";
        if (root.outcome === "copied")
            return "Copied to the clipboard";

        // Saved, possibly with a note — a screenshot whose file landed but
        // whose clipboard copy did not.
        const where = root.folder(root.path);
        const saved = where !== "" ? "Saved to " + where : "Saved";

        return root.detail !== "" ? saved + " · " + root.detail : saved;
    }

    // ~/Pictures out of /home/null/Pictures/screenshot-2026-12-17_09-14-02.png.
    // Written out rather than taken from an env var: this runs in the shell's
    // process, and the paths it is handed were built in a subshell from $HOME.
    function folder(file: string): string {
        const full = String(file ?? "");
        if (full === "")
            return "";

        const cut = full.lastIndexOf("/");
        const dir = cut > 0 ? full.slice(0, cut) : full;

        return dir.startsWith("/home/") && dir.indexOf("/", 6) > 0
            ? "~" + dir.slice(dir.indexOf("/", 6)) : dir;
    }

    Connections {
        target: RecorderService

        function onCaptureFinished(kind, outcome, path, detail) {
            root.kind = kind;
            root.outcome = outcome;
            root.path = path;
            root.detail = detail;

            AlertService.push("capture-done");
        }
    }

    Component {
        id: captureCard

        RowLayout {
            spacing: 8

            AlertIcon {
                name: root.glyph
                color: root.failed ? Config.dangerColor : Config.foregroundColor
                opacity: root.cancelled ? 0.45 : 1
            }

            Text {
                text: root.title
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.body
                color: root.failed ? Config.dangerColor : Config.foregroundColor
                opacity: root.failed ? 1 : 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    // Normal rather than low: an OSD-priority card is the right weight for a
    // level that is being dragged, where the next one is a moment behind it. A
    // capture's outcome happens once and is the only report of it there will
    // be, and a failure here is something you have to act on.
    Component.onCompleted:
        AlertService.register("capture-done", captureCard, AlertService.normal);
}
