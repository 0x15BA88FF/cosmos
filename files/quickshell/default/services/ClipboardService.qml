pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The clipboard: putting text on it, and the history behind it.
//
// Both halves live here because they are the same subject, and because the
// history's "promote" *is* a copy — routing it through anything else would
// mean two ideas of what copying is.
//
// Writing uses `wl-copy` rather than Qt's clipboard: it forks a small process
// that holds the selection, which is what keeps the text available after the
// island has closed. Qt's clipboard belongs to this surface, and the island's
// surface goes away a moment later.
//
// History comes from clipcatd, which this system already runs as a user
// service (modules/clipcat.nix) — so the launcher reads the history the rest
// of the session already shares rather than starting its own.
Singleton {
    id: root

    // The last thing copied, so a view can confirm what happened without
    // reading the clipboard back
    property string lastCopied: ""

    // Newest first, as clipcat reports them, one object per clip:
    //
    //   { id, preview, label, detail, isImage, imageKey }
    //
    // `label` is the row's line and `detail` the smaller one under it. They
    // are not the same thing as `preview`, which is kept verbatim because it
    // is what a search looks at.
    property var history: []

    property bool loaded: false

    // clipcatd is not answering — not running, or its socket is gone. A
    // different thing from an empty history, and the launcher says so.
    property bool unavailable: false

    // ---- image clips ----------------------------------------------------
    //
    // clipcat keeps image clips as files and will not hand them back: `get`
    // prints the same `[image/png …]` placeholder `list` does, and there is no
    // flag that says otherwise. What it *does* do is persist its history to
    // Config.clipboardHistoryPath — an index named `clips`, plus one PNG per
    // image clip under `images/` named by the hash of its bytes — and short of
    // speaking clipcat's gRPC that is the only route to the pixels.
    //
    // So this reads the index. Its records are length-prefixed, which is what
    // makes reading someone else's file safe to do:
    //
    //   i32 year · u16 day-of-year · u8 hour · u8 minute · u8 second
    //   u32 nanoseconds · 3 reserved bytes
    //   u64 mime length · mime · u64 data length · data
    //
    // and for an image record the "data" is the 32-byte hash, i.e. the
    // filename. Nothing beyond that walk is relied on, and a record that does
    // not read as one is stepped over rather than ending the parse — see
    // parseIndex, which is where the format's one real surprise is written
    // down. If header.json reports a schema other than the one below, none of
    // it runs at all: a thumbnail beside the wrong clip would be worse than no
    // thumbnail.
    //
    // The join is on the timestamp rather than on order or on the clip id. The
    // id is a hash clipcat computes and does not store here; the timestamp is
    // in both the index and the `list` preview, to the nanosecond.
    readonly property int indexSchema: 2

    // Whether anything has asked to see a thumbnail yet. The index is
    // megabytes, and a session that never opens the clipboard mode should
    // never read it.
    property bool indexWanted: false

    // Set once header.json has been read and agrees about the schema
    property bool indexReadable: false

    // stamp key -> image file url
    property var images: ({})

    // The history with its image clips resolved to files.
    //
    // Derived rather than folded into `history` because the two arrive
    // independently — the list is a process and the index is a file read — so
    // joining them in a binding lets whichever lands second complete the rows,
    // instead of the later one arriving to find the rows already built.
    readonly property var clips: root.history.map(clip => ({
        id: clip.id,
        preview: clip.preview,
        label: clip.label,
        detail: clip.detail,
        isImage: clip.isImage,
        // "" when the clip is text, and also when it is an image the index
        // did not account for — a history older than the cache, or a cache
        // that could not be read
        image: clip.isImage ? (root.images[clip.imageKey] ?? "") : ""
    }))

    function copy(text) {
        const value = String(text ?? "");
        if (value === "")
            return;

        // `--` so a value starting with a dash is text and not a flag
        Quickshell.execDetached(["wl-copy", "--", value]);
        root.lastCopied = value;
    }

    // Re-read on every entry into the mode rather than caching for the
    // session: a clipboard history that is one paste out of date is worse than
    // useless, and it is a single process call.
    function refresh() {
        // The image index is re-read alongside the list, and deliberately not
        // watched: clipcat rewrites it on every copy, and it is megabytes.
        // Setting `indexWanted` is what starts the first read; `reload` is for
        // every one after that.
        root.indexWanted = true;
        if (index.path !== "")
            index.reload();

        if (list.running)
            return;

        list.running = true;
    }

    // Promote a clip: clipcat makes it the current clipboard content, so the
    // next paste gives it. Its own verb rather than get-then-copy, which would
    // round-trip the content through this process for no reason and lose
    // anything that is not text.
    function promote(id) {
        const value = String(id ?? "");
        if (value === "")
            return;

        Quickshell.execDetached(["clipcatctl", "promote", value]);
    }

    // Drop a clip from the history.
    //
    // The local list is updated to what clipcat was *told* rather than waiting
    // to be re-read: the row has to leave from under the cursor, and the
    // `refresh()` on the next entry into the mode is what reconciles if the
    // removal did not take.
    //
    // execDetached like `promote`, and for the same reason — there is nothing
    // to read back, and a Process here would need a queue to survive a button
    // being clicked twice before the first call returned.
    function remove(id) {
        const value = String(id ?? "");
        if (value === "")
            return;

        Quickshell.execDetached(["clipcatctl", "remove", value]);
        root.history = root.history.filter(clip => clip.id !== value);
    }

    // Throw the whole history away.
    //
    // Optimistic like `remove`, and for the same reason — but note what it
    // does *not* touch: `clipcatctl clear` empties the history, and the
    // current clipboard content is whatever process is holding the selection,
    // so what you last copied still pastes. That is the behaviour clipcat
    // gives and this does not try to improve on it.
    //
    // The button for this is held rather than clicked (see LauncherView):
    // there are hundreds of clips behind it and no undo.
    function clear() {
        Quickshell.execDetached(["clipcatctl", "clear"]);

        root.history = [];
        root.images = ({});
    }

    // Substring match over the previews.
    //
    // Approximate by construction: clipcat's `list` gives a flattened,
    // truncated preview per clip, and that is what gets searched. Searching
    // the full content would mean a `get` per clip — 630 processes on this
    // machine — for a launcher list that shows eight rows.
    //
    // The preview is also what an image clip is searched by, which is why it
    // is kept verbatim: "png" and "image" find the images.
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];
        const clips = root.clips;

        for (let i = 0; i < clips.length && out.length < max; i++) {
            const clip = clips[i];
            if (needle === "" || clip.preview.toLowerCase().indexOf(needle) >= 0)
                out.push(clip);
        }

        return out;
    }

    // One clip, as the launcher wants to show it.
    //
    // An image clip has no text to preview, so clipcat prints its metadata in
    // brackets instead — `[image/png 585.09 KiB <timestamp>]`. That is a
    // placeholder and not content, and putting it in a row as if it were the
    // clip read as a clip of that literal string. Split out instead: a name,
    // the format and size under it, and the timestamp kept to find the file
    // by.
    function describe(id, preview) {
        const image =
            /^\[(image\/[\w.+-]+) (\d+(?:\.\d+)? [KMGT]?i?B) (\S+)\]$/.exec(preview);

        if (image === null) {
            return {
                id: id,
                preview: preview,
                label: preview,
                // No detail: a text clip's preview *is* the content, and it
                // wants the whole row before it elides
                detail: "",
                isImage: false,
                imageKey: ""
            };
        }

        const stamp = root.parseStamp(image[3]);
        const format = image[1].slice("image/".length).toUpperCase();
        const detail = format + "  ·  " + image[2];

        return {
            id: id,
            preview: preview,
            label: "Image",
            // The time is the thing that tells two screenshots apart when the
            // thumbnail is 24px and they are both of the same editor
            detail: stamp === null ? detail
                : detail + "  ·  " + Qt.formatDateTime(new Date(stamp.ms), "d MMM HH:mm"),
            isImage: true,
            imageKey: stamp === null ? "" : stamp.key
        };
    }

    // The timestamp clipcat prints beside an image clip, as the key the index
    // is joined on and the moment to show. null when it does not parse.
    //
    // Hand-parsed rather than handed to Date.parse: clipcat prints nanoseconds
    // with trailing zeros stripped, and a fractional part that is not exactly
    // three digits long is outside what the Date Time String Format asks an
    // engine to accept.
    function parseStamp(text) {
        const match =
            /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?Z$/
                .exec(String(text ?? ""));
        if (match === null)
            return null;

        const ms = Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]),
                            Number(match[4]), Number(match[5]), Number(match[6]));
        const nanos = Number(((match[7] ?? "") + "000000000").slice(0, 9));

        return { ms: ms, key: root.stampKey(ms, nanos) };
    }

    // Whole seconds and nanoseconds, kept apart: the index carries nanoseconds
    // as their own field and milliseconds would throw the rest away, which is
    // most of what makes the join unambiguous.
    function stampKey(ms, nanos) {
        return String(ms) + ":" + String(nanos);
    }

    // The image index, walked. See the note above for the record layout.
    //
    // Resynchronising rather than all-or-nothing, which the file turned out to
    // need: measured over a 1,900-record history, three large clips declare
    // more data than they actually store, and a strict walk lands mid-text
    // after the first of them and gives up with four of the sixteen image
    // records found. So an offset that does not read as a record is stepped
    // over a byte at a time until the layout fits again. Measured after the
    // change: one resync, all sixteen found, a few milliseconds over 1.6 MB.
    //
    // What makes that safe is how much has to line up for an offset to read as
    // a record at all — see readRecord. And a false positive would then have
    // to carry exactly 32 bytes under an `image/*` mime *and* land on the same
    // nanosecond as a clip actually in the history before it could put the
    // wrong picture on a row.
    function parseIndex(buffer) {
        const out = ({});
        if (!buffer || buffer.byteLength === undefined)
            return out;

        const view = new DataView(buffer);
        const bytes = new Uint8Array(buffer);
        const length = buffer.byteLength;
        const images = Config.clipboardHistoryPath + "/images/";
        let at = 0;

        while (at < length) {
            const record = root.readRecord(view, bytes, at, length);

            if (record === null) {
                at += 1;
                continue;
            }

            if (record.mime.indexOf("image/") === 0 && record.dataLength === 32) {
                // The hash, hex-encoded, which is the file's name
                let name = "";
                for (let i = 0; i < 32; i++) {
                    const byte = bytes[record.dataAt + i];
                    name += (byte < 16 ? "0" : "") + byte.toString(16);
                }

                // Always .png, whatever the mime says: clipcat re-encodes what
                // it caches, which is also why the size in the preview is the
                // clipboard's and not the file's. A name that is wrong anyway
                // simply fails to load, and the row keeps its glyph.
                out[root.stampKey(record.ms, record.nanos)] =
                    "file://" + images + name + ".png";
            }

            at = record.dataAt + record.dataLength;
        }

        return out;
    }

    // One record at `at`, or null if nothing there reads as one.
    //
    // Every field is checked against what it can possibly be rather than just
    // being read, because this doubles as the test the resync walk steps with:
    // a year in range, a real day of the year, a wall clock, something shaped
    // like a mime type, and a length that fits inside the file. Loose enough
    // and the walk would resynchronise onto noise.
    function readRecord(view, bytes, at, length) {
        // The shortest a record can be: the 16-byte header, the two length
        // fields, and the shortest mime worth the name
        if (at + 32 > length)
            return null;

        const year = view.getInt32(at, true);
        if (year < 1970 || year > 9999)
            return null;

        const dayOfYear = view.getUint16(at + 4, true);
        if (dayOfYear < 1 || dayOfYear > 366)
            return null;

        const hour = bytes[at + 6];
        const minute = bytes[at + 7];
        const second = bytes[at + 8];
        if (hour > 23 || minute > 59 || second > 60)
            return null;

        // 128 is generous for a mime type and bounds the string built below,
        // so a length that read as plausible but is not one cannot turn into
        // megabytes of garbage
        const mimeLength = root.readLength(view, at + 16);
        if (mimeLength < 3 || mimeLength > 128 || at + 24 + mimeLength + 8 > length)
            return null;

        let mime = "";
        for (let i = 0; i < mimeLength; i++)
            mime += String.fromCharCode(bytes[at + 24 + i]);

        if (!/^[a-z]+\/[\x20-\x7e]+$/.test(mime))
            return null;

        const lengthAt = at + 24 + mimeLength;
        const dataLength = root.readLength(view, lengthAt);
        if (dataLength < 0 || lengthAt + 8 + dataLength > length)
            return null;

        return {
            mime: mime,
            dataAt: lengthAt + 8,
            dataLength: dataLength,
            ms: Date.UTC(year, 0, dayOfYear, hour, minute, second),
            nanos: view.getUint32(at + 9, true)
        };
    }

    // A 64-bit little-endian length, read as two words because V4's DataView
    // cannot be relied on for getBigUint64 — and because a clip past 4 GiB is
    // a parse that has gone wrong rather than a clip.
    function readLength(view, at) {
        if (view.getUint32(at + 4, true) !== 0)
            return -1;

        return view.getUint32(at, true);
    }

    Process {
        id: list

        // `<16-hex-id>: <preview>`, newest first, one line per clip — verified
        // against a 630-clip history: clipcat flattens and truncates previews
        // itself, so there are never embedded newlines to confuse this.
        command: ["clipcatctl", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const out = [];

                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    const split = line.indexOf(": ");
                    if (split < 0)
                        continue;

                    const id = line.slice(0, split).trim();
                    const preview = line.slice(split + 2);

                    // Ignore anything that is not an id line, so a stray
                    // warning on stdout cannot become a clip
                    if (!/^[0-9a-f]{6,}$/.test(id))
                        continue;

                    if (preview.trim() === "")
                        continue;

                    out.push(root.describe(id, preview));
                }

                root.history = out;
                root.loaded = true;
                root.unavailable = false;
            }
        }

        // Both parameters declared, as KanataService does: naming only the
        // first leaves exitStatus's type unresolved and qmllint says so
        onExited: function (exitCode, exitStatus) {
            // A non-zero exit means clipcatd did not answer. Keep whatever
            // history was already read — a stale list still beats an empty one
            // — but say that it could not be refreshed.
            if (exitCode !== 0) {
                root.loaded = true;
                root.unavailable = root.history.length === 0;
            }
        }
    }

    // The schema gate. Read before the index and not with it, so a clipcat
    // that has changed its format costs one small file read and no walk.
    FileView {
        id: header

        path: root.indexWanted
            ? Config.clipboardHistoryPath + "/header.json" : ""

        onLoaded: {
            let schema = -1;

            try {
                schema = JSON.parse(header.text()).schema;
            } catch (error) {
                schema = -1;
            }

            root.indexReadable = schema === root.indexSchema;
        }

        // No history persisted yet, or no clipcat. Thumbnails are off and
        // nothing says so: the clips themselves are still listed, and an image
        // clip without its file is a row with a glyph on it.
        onLoadFailed: root.indexReadable = false
    }

    FileView {
        id: index

        path: root.indexReadable
            ? Config.clipboardHistoryPath + "/clips" : ""

        onLoaded: root.images = root.parseIndex(index.data())
        onLoadFailed: root.images = ({})
    }
}
