pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Every keybind Hyprland currently holds, for the launcher's keybinds mode.
//
// The source is `hyprctl binds -j`, which is the compositor's live table
// rather than a second copy of the keymap kept here. That matters more than it
// usually does: this Hyprland is configured in Lua, so the config is a program
// rather than a list, and any cheatsheet built by reading `hyprland.lua` would
// be re-implementing its loops — the four direction binds, the ten workspace
// binds and the ten launcher-mode binds are all generated. Asking the
// compositor what it ended up with is both shorter and incapable of drifting.
//
// What it costs: the reply says nothing useful about *what a bind does*. Every
// entry comes back with `"dispatcher": "__lua"` and an `arg` that is an index
// into the Lua engine's callback table, so the only human-readable field is
// `description` — the one the config passes to `hl.bind`. A bind written
// without one cannot be described here by any amount of cleverness; it has to
// be given a description in `files/hyprland/hyprland.lua`, which is why the
// undescribed ones were given theirs in the same change that added this.
Singleton {
    id: root

    // { id, group, action, combo, haystack }, grouped and sorted
    property var binds: []

    property bool loaded: false

    function refresh() {
        if (query.running)
            return;

        query.running = true;
    }

    // Modifier bits, as Hyprland reports them in `modmask`.
    //
    // Named here rather than inferred: the mask is a plain X11 modifier mask,
    // so the values are fixed and the only thing that varies is which of them
    // a config actually uses.
    readonly property var modifierBits: [
        { bit: 64, name: "Super" },
        { bit: 4, name: "Ctrl" },
        { bit: 8, name: "Alt" },
        { bit: 1, name: "Shift" }
    ]

    // Keys whose Hyprland spelling is not what is printed on the key.
    //
    // The media and brightness keys are the reason this exists:
    // "XF86AudioRaiseVolume" in a cheatsheet is noise, and the key it means
    // has a speaker drawn on it. The punctuation names are the same problem a
    // size smaller — a prefix of "bracketright" teaches nobody that the key is
    // "]".
    readonly property var keyNames: ({
        "XF86AudioRaiseVolume": "Volume up",
        "XF86AudioLowerVolume": "Volume down",
        "XF86AudioMute": "Mute",
        "XF86AudioMicMute": "Mic mute",
        "XF86AudioPlay": "Play/Pause",
        "XF86AudioNext": "Next track",
        "XF86AudioPrev": "Previous track",
        "XF86MonBrightnessUp": "Brightness up",
        "XF86MonBrightnessDown": "Brightness down",
        "SUPER_L": "Super",
        "Return": "Enter",
        "Grave": "`",
        "bracketleft": "[",
        "bracketright": "]",
        "semicolon": ";",
        "apostrophe": "'",
        "comma": ",",
        "period": ".",
        "slash": "/",
        "backslash": "\\",
        "equal": "=",
        "minus": "-",
        "space": "Space",
        "mouse:272": "Left click",
        "mouse:273": "Right click",
        "mouse:274": "Middle click"
    })

    function keyLabel(key) {
        const raw = String(key ?? "");
        if (raw === "")
            return "";

        const mapped = root.keyNames[raw];
        if (mapped !== undefined)
            return mapped;

        // A bare letter is printed uppercase because that is what is on the
        // keycap, not because the bind wants Shift — Hyprland reports "h" and
        // "H" for the same physical key depending only on how the config
        // spelled it.
        if (raw.length === 1)
            return raw.toUpperCase();

        return raw;
    }

    // "Super+Shift+Q". Modifiers in a fixed order rather than in mask order,
    // so the same combination always reads the same way round.
    //
    // Joined without spaces because the launcher is 380px wide and the combo
    // shares its row with the action it describes. " + " costs two characters
    // a modifier, which is most of the width of the worst case here
    // (Super+Shift+Ctrl+L, the resize binds) for no added clarity — nobody
    // reads "Super+Shift+Ctrl+L" as one key.
    function comboLabel(modmask, key) {
        const mask = Number(modmask ?? 0);
        const parts = [];

        for (let i = 0; i < root.modifierBits.length; i++) {
            if (mask & root.modifierBits[i].bit)
                parts.push(root.modifierBits[i].name);
        }

        const name = root.keyLabel(key);

        // A bind on a modifier alone — tapping Super — reports that modifier
        // in the mask as well as in the key, because it is still held at the
        // moment of its own release. "Super + Super" is not a key combination
        // anybody recognises.
        if (name !== "" && parts[parts.length - 1] === name)
            parts.pop();

        if (name !== "")
            parts.push(name);

        return parts.join("+");
    }

    // Matches the action, the group and the combo, so the list answers both
    // halves of the question it exists for: "what does Super+Shift+S do" and
    // "what was the key for a screenshot".
    //
    // Spaces split into independent terms that must all match somewhere, which
    // is what makes "super s" find the screenshot bind without the query
    // having to be spelled the way the combo prints.
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        // 0 means "all of them", the same convention EmojiService.search uses
        // and for the same reason — this is a mode you browse, not one you
        // take the top few answers from.
        const all = root.binds.length;
        const max = (limit === undefined || limit === null || limit <= 0)
            ? all : limit;
        const terms = needle === "" ? [] : needle.split(/\s+/);
        const out = [];

        for (let i = 0; i < root.binds.length && out.length < max; i++) {
            const bind = root.binds[i];
            let hit = true;

            for (let t = 0; t < terms.length; t++) {
                if (bind.haystack.indexOf(terms[t]) < 0) {
                    hit = false;
                    break;
                }
            }

            if (hit)
                out.push(bind);
        }

        return out;
    }

    // The glyph for a group, so the list has a shape per group rather than one
    // repeated key icon down the whole column. Groups come from the config's
    // own description prefixes, so this is keyed on those.
    // Only the groups an icon is actually *right* for. "Setting" is left out
    // deliberately: the icon set has no cog or sliders, and its two members
    // are Do Not Disturb and Night Light — a bell or a moon would name one of
    // them and mislabel the other. The fallback keyboard glyph says "keybind",
    // which is true of every row here, and the sublabel names the group
    // anyway.
    readonly property var groupIcons: ({
        "App": "layout-grid",
        "Capture": "camera",
        "Input": "touchpad",
        "Power": "power",
        "Shell": "zap",
        "Window": "app-window-mac",
        "Workspace": "layout-grid-circles"
    })

    function groupIcon(group) {
        return root.groupIcons[group] ?? "keyboard";
    }

    Process {
        id: query

        command: ["hyprctl", "binds", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(String(text || "[]"));
                } catch (error) {
                    // A malformed reply leaves the previous list alone rather
                    // than emptying the cheatsheet
                    root.loaded = true;
                    return;
                }

                const out = [];
                const seen = ({});

                for (let i = 0; i < list.length; i++) {
                    const bind = list[i];

                    const description = String(bind.description ?? "").trim();

                    // Undescribed binds are skipped rather than listed by
                    // their key alone. A row that says "Super + Ctrl + F" and
                    // nothing else is not a cheatsheet entry — it is the
                    // question the cheatsheet was opened to answer.
                    if (description === "")
                        continue;

                    const combo = root.comboLabel(bind.modmask, bind.key);
                    if (combo === "")
                        continue;

                    // Submap binds are a different keyboard altogether: they
                    // only exist while that submap is active, so listing them
                    // beside the global ones would be listing keys that mostly
                    // do nothing.
                    if (String(bind.submap ?? "") !== "")
                        continue;

                    const colon = description.indexOf(":");
                    const group = colon > 0
                        ? description.slice(0, colon).trim() : "Other";
                    const action = colon > 0
                        ? description.slice(colon + 1).trim() : description;

                    // The config binds several keys to one action on purpose —
                    // the arrow keys and hjkl focus the same four directions,
                    // and both get the same description. Two identical rows
                    // differing only in a key nobody is looking at is noise, so
                    // the first spelling wins and the duplicate is dropped.
                    const key = group + " " + action + " " + combo;
                    if (seen[key])
                        continue;
                    seen[key] = true;

                    out.push({
                        id: key,
                        group: group,
                        action: action,
                        combo: combo,
                        haystack: (group + " " + action + " " + combo)
                            .toLowerCase()
                    });
                }

                // Grouped, and alphabetical within a group. The order is fixed
                // rather than following Hyprland's table, because the table is
                // the order the config happened to declare binds in — which
                // puts the ten workspace binds in the middle of the window
                // ones, and changes whenever a line moves.
                out.sort((a, b) =>
                    a.group === b.group
                        ? a.action.localeCompare(b.action)
                        : a.group.localeCompare(b.group));

                root.binds = out;
                root.loaded = true;
            }
        }
    }
}
