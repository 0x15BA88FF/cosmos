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

            out.push({
                emoji: glyph,
                name: name,
                keywords: (group + " " + subgroup).replace(/-/g, " ")
            });
        }

        return out;
    }

    // Name first, then the group/subgroup keywords, with whole-word and
    // prefix matches ahead of mid-word ones — so "cat" reaches the cat before
    // "multiplication" and "fire" the flame before "firecracker".
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];

        if (root.entries.length === 0)
            return out;

        if (needle === "") {
            // No query: the head of the list, which Unicode orders by group,
            // so it opens on the smileys rather than on nothing
            for (let i = 0; i < Math.min(max, root.entries.length); i++)
                out.push(root.entries[i]);
            return out;
        }

        const scored = [];
        for (let i = 0; i < root.entries.length; i++) {
            const entry = root.entries[i];
            const name = entry.name;

            let score = -1;
            if (name === needle)
                score = 0;
            else if (name.startsWith(needle))
                score = 1;
            else if (name.indexOf(" " + needle) >= 0)
                score = 2;
            else if (name.indexOf(needle) >= 0)
                score = 3;
            else if (entry.keywords.indexOf(needle) >= 0)
                score = 4;

            if (score >= 0)
                scored.push({ entry: entry, score: score, at: i });
        }

        // Stable: equal scores keep Unicode's own order
        scored.sort((a, b) => a.score - b.score || a.at - b.at);

        for (let i = 0; i < Math.min(max, scored.length); i++)
            out.push(scored[i].entry);

        return out;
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
