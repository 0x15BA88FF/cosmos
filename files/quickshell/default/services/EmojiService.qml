pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Emoji, from Unicode's own emoji-test.txt.
//
// The data is not kept in this repo. `modules/quickshell.nix` links it out of
// the `unicode-emoji` package to Config.emojiDataPath, so the list tracks the
// standard rather than whatever was current when someone typed it out, and the
// names are the official CLDR ones people actually search by.
//
// Loaded on first use rather than at startup: it is ~5,500 lines and nothing
// needs it until the emoji mode is opened for the first time in a session.
Singleton {
    id: root

    // { emoji, name, keywords } — keywords is the group and subgroup, so
    // "face", "food", "flag" and friends find things their names never mention
    property var entries: []

    property bool loaded: false
    property bool loading: false

    // Set when the data file is not there, which on this system means the
    // link exists only after a rebuild. The view says so rather than showing
    // an empty list and letting it read as "no emoji match".
    property bool unavailable: false

    function load() {
        if (root.loaded || root.loading)
            return;

        root.loading = true;
        data.reload();
    }

    // Parse once into a flat array. The format is one sequence per line:
    //
    //   1F600 ; fully-qualified  # 😀 E1.0 grinning face
    //
    // with `# group:` / `# subgroup:` headers in between. Only
    // fully-qualified rows are taken — the minimally-qualified and unqualified
    // rows are the same emoji again, without their variation selectors.
    //
    // Skin-tone variants are dropped. There are five of nearly every gesture
    // and person, they all share a name, and they would push everything else
    // out of an eight-row list.
    function parse(text) {
        const lines = String(text ?? "").split("\n");
        const out = [];

        let group = "";
        let subgroup = "";

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];

            if (line.startsWith("#")) {
                const groupAt = line.indexOf("group:");
                if (groupAt >= 0) {
                    const value = line.slice(groupAt + 6).trim().toLowerCase();
                    if (line.indexOf("subgroup:") >= 0)
                        subgroup = value;
                    else
                        group = value;
                }
                continue;
            }

            if (line.indexOf("; fully-qualified") < 0)
                continue;

            const hash = line.indexOf("#");
            if (hash < 0)
                continue;

            // "😀 E1.0 grinning face" -> glyph, version, name
            const rest = line.slice(hash + 1).trim();
            const firstSpace = rest.indexOf(" ");
            if (firstSpace < 0)
                continue;

            const glyph = rest.slice(0, firstSpace);
            const afterGlyph = rest.slice(firstSpace + 1).trim();

            // Drop the "E1.0" version token
            const versionEnd = afterGlyph.indexOf(" ");
            if (versionEnd < 0)
                continue;

            const name = afterGlyph.slice(versionEnd + 1).trim();
            if (name === "" || name.indexOf("skin tone") >= 0)
                continue;

            // The name is kept with its capitals for the launcher to print,
            // and lowercased alongside it for search. Most CLDR names are
            // lowercase, but the flags are proper nouns ("flag: Japan"), so
            // searching the displayed name without folding case would make
            // every country name unfindable.
            out.push({
                emoji: glyph,
                name: name,
                searchName: name.toLowerCase(),
                keywords: (group + " " + subgroup).replace(/-/g, " ")
            });
        }

        return out;
    }

    // One query token against one entry. Lower is better; -1 is no match.
    //
    // Name first, then the group/subgroup keywords, with whole-word and
    // prefix matches ahead of mid-word ones — so "cat" reaches the cat before
    // "multiplication" and "fire" the flame before "firecracker".
    function scoreToken(entry, token) {
        const name = entry.searchName;

        if (name === token)
            return 0;
        if (name.startsWith(token))
            return 1;
        if (name.indexOf(" " + token) >= 0)
            return 2;
        if (name.indexOf(token) >= 0)
            return 3;
        if (entry.keywords.indexOf(token) >= 0)
            return 4;

        return -1;
    }

    // Every match, not a page's worth.
    //
    // This is the one mode whose whole data set is worth walking: a page of
    // results that stops at an arbitrary cap is not a list you can browse,
    // and because the launcher only instantiates the visible window, handing
    // back all ~1,900 entries costs an array and nothing on screen. An empty
    // query returns the lot, in Unicode's group order, so the grid scrolls
    // through every category rather than the first 144.
    //
    // `limit <= 0` means no limit. Kept as a parameter because every other
    // service in the launcher uses the same signature.
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim()
            .replace(/\s+/g, " ");

        const all = root.entries.length;
        const max = (limit === undefined || limit === null || limit <= 0)
            ? all : limit;
        const out = [];

        if (all === 0)
            return out;

        if (needle === "") {
            // No query: everything, which Unicode orders by group, so it
            // opens on the smileys rather than on nothing
            for (let i = 0; i < Math.min(max, all); i++)
                out.push(root.entries[i]);
            return out;
        }

        // Every token has to match something — name or keyword — so "smiling
        // face" narrows rather than looking for that exact phrase, and
        // "flag japan" reaches the flag by its group and its name together.
        const tokens = needle.split(" ");

        const scored = [];
        for (let i = 0; i < all; i++) {
            const entry = root.entries[i];

            let total = 0;
            let matched = true;

            for (let t = 0; t < tokens.length; t++) {
                const score = root.scoreToken(entry, tokens[t]);
                if (score < 0) {
                    matched = false;
                    break;
                }
                total += score;
            }

            if (matched)
                scored.push({ entry: entry, score: total, at: i });
        }

        // Stable: equal scores keep Unicode's own order
        scored.sort((a, b) => a.score - b.score || a.at - b.at);

        for (let i = 0; i < Math.min(max, scored.length); i++)
            out.push(scored[i].entry);

        return out;
    }

    // ---- typing ---------------------------------------------------------
    //
    // Put it in the text you were writing, which is what picking an emoji is
    // nearly always for. The clipboard route costs two more keystrokes and
    // throws away whatever was on the clipboard — often the thing you were
    // about to paste — so typing is the primary action here and copying is the
    // second one, rather than the other way round.
    //
    // `wtype` sends the characters to whatever the compositor has focused, and
    // while the launcher is up that is the island: it holds the keyboard on
    // its layer surface (IslandModule.wantsExclusiveFocus). So the typing has
    // to wait for the surface to let go and for focus to land back on the
    // window underneath — which is what `-s` is, a sleep wtype takes itself
    // after connecting, so the wait does not need a timer on this side.
    //
    // A Process rather than `Quickshell.execDetached`, which this used first.
    // Detached, a wtype that could not do its job said so to nobody: there is
    // no exit code and no stderr to read, so "the emoji did not appear" was
    // indistinguishable from "wtype was never run" from "the compositor
    // refused the virtual keyboard". Nothing is gained by detaching — the
    // island hiding does not end this process, only the surface goes away
    // while the shell stays — so the failure is kept where it can be read.
    //
    // What came back is published for the island's `launcher state` IPC, which
    // is the only way to see it: by the time wtype runs, the surface that
    // could have shown an error is gone.
    property string lastTyped: ""

    // -1 until wtype has exited at least once this session
    property int lastTypeExit: -1

    property string lastTypeError: ""

    function type(emoji) {
        const value = String(emoji ?? "");
        if (value === "")
            return;

        // A second pick before the first has finished: one Process holds one
        // command, and restarting it would drop the emoji already on its way.
        // Let the first finish — it is a quarter of a second — rather than
        // queueing, which would mean holding a list to serve a case that needs
        // two picks inside 250ms.
        if (typist.running)
            return;

        root.lastTyped = value;
        root.lastTypeExit = -1;
        root.lastTypeError = "";

        // Set rather than bound: a binding on `lastTyped` is read when the
        // process starts, and starting it on the same line as the write is
        // exactly the ordering a binding does not promise.
        //
        // `--` so the text is text and not a flag. No emoji starts with a
        // dash, but the next thing typed through here might.
        typist.command = ["wtype", "-s", String(Config.typeFocusDelay),
                          "--", value];
        typist.running = true;
    }

    Process {
        id: typist

        stderr: StdioCollector {
            onStreamFinished: root.lastTypeError = String(text || "").trim()
        }

        // Both parameters declared even though only the first is read, as
        // KanataService does: naming only `exitCode` leaves exitStatus's type
        // unresolved and qmllint says so
        onExited: function (exitCode, exitStatus) {
            root.lastTypeExit = exitCode;
        }
    }

    function copy(emoji) {
        ClipboardService.copy(emoji);
    }

    FileView {
        id: data

        path: Config.emojiDataPath

        onLoaded: {
            root.entries = root.parse(data.text());
            root.loaded = true;
            root.loading = false;
            root.unavailable = root.entries.length === 0;
        }

        onLoadFailed: {
            // Almost always "the system has not been rebuilt since the link
            // was added", which is a different thing from an empty search
            root.loaded = true;
            root.loading = false;
            root.unavailable = true;
        }
    }
}
