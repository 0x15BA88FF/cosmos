pragma Singleton

import Quickshell
import QtQuick

// What there is to wear, and what each one is made of.
//
// The middle layer of three: `Tailwind` holds Tailwind's primitives, this holds
// shadcn's semantic *roles*, and views read the roles through `Config`. The
// split is the whole point of the exercise — a view that says "border" keeps
// saying the right thing when the theme changes, where a view that said
// `Qt.alpha(foregroundColor, 0.16)` was asserting a colour no theme could move.
//
// **Pure data, and deliberately dependency-free.** It reads `Tailwind` and
// nothing else; in particular it must never read `Config`, because `Config`
// reads the active theme from here by way of `ThemeService` and the cycle
// would be a load-order trap rather than an error anyone could see.
//
// ---- the role vocabulary is shadcn's, unchanged -------------------------
//
// Seventeen roles in eight pairs plus three singles, named exactly as shadcn
// names them so that anything written against shadcn reads straight across.
// They were adopted because the fit to what this shell already had is close to
// exact, not because they were fashionable:
//
//   background/foreground   the pill, the panel, the lock's ground
//   card/…Foreground        alert and toast cards floating over it
//   popover/…Foreground     menus, device lists, the launcher's rows
//   primary/…Foreground     the one emphatic control on a surface
//   secondary/…Foreground   a quiet filled control: a slider track, a tile bed
//   muted/…Foreground       dim fills, and the dim half of every text pair
//   accent/…Foreground      hover. shadcn's own components are `hover:bg-accent`
//   destructive/…Foreground danger, and what reads on top of it
//   border, input           hairlines, and the edge of something you type in
//   ring                    the keyboard focus ring
//
// `ring` is the one worth pointing at. shadcn carries a dedicated focus-ring
// token, and this shell has an entire keyboard ring subsystem
// (IslandModule.selectionRing) that had been drawing itself in foreground at
// some opacity. The two concepts are the same concept.
//
// ---- and three roles that are not shadcn's ------------------------------
//
// shadcn is a web component library and has no word for the things a shell
// puts *behind* itself. These are additions, kept to three so the vocabulary
// stays recognisable:
//
//   scrim     the dim backdrop behind an open island, and the lock's wash
//             over the wallpaper. The one token that is legitimately
//             translucent — a scrim with no alpha is a wall.
//   shadow    what a drop shadow is made of
//   accents   the launcher's six mode colours and the OSDs', as a named map
//
// `accents` is a map rather than shadcn's `chart-1..5` because these are not a
// sequence — each one *identifies* something, and a theme that renumbered them
// would move the launcher's "Apps" circle to a different colour for no reason.
// A theme may override any subset; what it leaves out falls back to the fixed
// Tailwind defaults below, which is what keeps a mode's identity stable across
// themes unless a theme has a reason to disagree.
Singleton {
    id: root

    // ---- the default accents -------------------------------------------
    //
    // Stored as a *hue*, not as a colour, and that is the fix for the thing
    // that made Light unusable.
    //
    // These were fixed steps — teal-400, amber-400, sky-400 — chosen by eye
    // against a near-black panel, where a 400 sits bright and legible. Put the
    // same amber-400 on the Light theme's white card and it is a pale smear:
    // the status dots, the OSD bars and the launcher's mode circles all lost
    // their contrast the moment the background inverted. A colour that is
    // correct on one ground is not a colour, it is a coincidence.
    //
    // So a hue picks the *step* from the theme's own tone. Dark themes take
    // 400, light themes take 600 — which is not a number anyone invented here
    // either: it is the pairing Tailwind's own docs use for coloured text
    // (`text-sky-600 dark:text-sky-400`), and shadcn's components follow it.
    //
    // A theme may still override any accent outright with a literal, which is
    // what the three authored palettes do — Gruvbox has its own opinion about
    // what red is and no Tailwind step is going to improve on it.
    readonly property var accentHues: ({
        danger: "red",
        success: "green",
        warning: "amber",
        // indigo rather than blue, and violet for volume: these are the
        // Tailwind hues *nearest* the colours this shell already wore, picked
        // so that adopting the palette moves the look as little as it can.
        // #5b6cff was within a nudge of indigo and #8b7cf7 of violet; nobody
        // had written down that they were approximating Tailwind, but they
        // were.
        info: "indigo",
        // The volume and mic OSDs' bar and glyph
        volume: "violet",
        // The backlight OSD, and the night-light button
        backlight: "amber",
        // The launcher's six modes, one circle each
        apps: "teal",
        actions: "indigo",
        shell: "pink",
        emoji: "orange",
        dictionary: "sky",
        theme: "violet",

        // ---- the metrics -------------------------------------------
        //
        // The status view's gauges and the status indicator's arcs. These
        // were seven literals scattered across three files — `#ff5a1f`,
        // `#2ee59d`, `#f5e72a` and friends, saturated mid-tones picked
        // against a near-black pill — plus a second, *different* set in the
        // indicator, so CPU was orange in one place and blue in another.
        // None of them moved with the theme and none of them survived a
        // light one.
        //
        // Two hues changed on the way in, to buy separation rather than for
        // taste: RAM was yellow and is violet, Network was violet and is
        // cyan. The indicator draws CPU and RAM as two bare arcs at 24px
        // with no label or tooltip between them, so colour is the only
        // thing telling them apart — orange against violet survives that,
        // orange against yellow does not.
        cpu: "orange",
        gpu: "emerald",
        ram: "violet",
        disk: "sky",
        battery: "green",
        temp: "rose",
        network: "cyan"
    })

    // The step an accent takes on a given tone. One rule, so that adding an
    // accent cannot get it wrong and adding a theme cannot either.
    function accentStep(dark: bool): int {
        return dark ? 400 : 600;
    }

    // ---- the ramp ---------------------------------------------------------
    //
    // shadcn's own dark and light token sets, as a function of a Tailwind
    // scale. Every grey-based theme here is one call to this, which is what
    // makes "add a base theme" mean naming a scale rather than authoring
    // nineteen more hexes — and, more to the point, makes them all correct by
    // construction. Hand-authored sets are where unreadable text comes from,
    // and only three of these are hand-authored.
    //
    // `lift` shifts every *surface* one step lighter without touching the
    // text. It exists for "Dim", which is the dark theme for people who find
    // near-black too hard an edge, and it is a parameter rather than a fourth
    // authored palette because that is exactly all Dim is.
    function ramp(scale: string, dark: bool, lift: int): var {
        const c = Tailwind.scale(scale);

        if (dark) {
            // Surfaces, deepest first. `lift` indexes into this.
            const surface = [950, 900, 800, 700, 600];
            const at = function(i) { return c[surface[Math.min(i, 4)]]; };

            return {
                background: at(lift),
                foreground: c[50],

                card: at(lift + 1),
                cardForeground: c[50],
                popover: at(lift + 1),
                popoverForeground: c[50],

                // Inverted, as shadcn's dark set is: the emphatic thing on a
                // dark surface is a light one.
                primary: c[50],
                primaryForeground: at(lift),

                secondary: at(lift + 2),
                secondaryForeground: c[50],
                muted: at(lift + 2),
                mutedForeground: c[400],
                accent: at(lift + 2),
                accentForeground: c[50],

                destructive: Tailwind.red[500],
                destructiveForeground: c[50],

                border: at(lift + 2),
                input: at(lift + 2),

                // Brighter than shadcn's, deliberately. On the web a focus
                // ring is an accessibility affordance most people never see;
                // here it is the whole of keyboard navigation and has to be
                // findable at a glance across a panel.
                ring: c[300],

                scrim: Qt.rgba(0, 0, 0, 0.6),
                shadow: Qt.rgba(0, 0, 0, 0.35)
            };
        }

        return {
            background: Tailwind.white,
            foreground: c[950],

            card: Tailwind.white,
            cardForeground: c[950],
            popover: Tailwind.white,
            popoverForeground: c[950],

            primary: c[900],
            primaryForeground: c[50],

            secondary: c[100],
            secondaryForeground: c[900],
            muted: c[100],
            mutedForeground: c[500],
            accent: c[100],
            accentForeground: c[900],

            destructive: Tailwind.red[500],
            destructiveForeground: Tailwind.white,

            border: c[200],
            input: c[200],
            ring: c[400],

            scrim: Qt.rgba(0, 0, 0, 0.4),
            shadow: Qt.rgba(0, 0, 0, 0.18)
        };
    }

    // ---- the three authored sets -------------------------------------------
    //
    // Nord, Gruvbox and Rosé Pine are palettes in their own right, with their
    // own published hexes and their own opinions. Deriving them from a Tailwind
    // scale would produce something that was neither — so these are written
    // out, and they are the only sets in this file that want checking by eye.
    //
    // Each overrides its accents as well. A Tailwind sky-400 circle in a
    // Gruvbox panel is the one thing that would give away that the theme is a
    // skin over somebody else's palette.

    readonly property var nord: ({
        // nord0..nord3 are the "polar night" greys, nord4..6 "snow storm"
        background: "#2e3440",
        foreground: "#eceff4",
        card: "#3b4252",
        cardForeground: "#eceff4",
        popover: "#3b4252",
        popoverForeground: "#eceff4",
        primary: "#88c0d0",
        primaryForeground: "#2e3440",
        secondary: "#434c5e",
        secondaryForeground: "#eceff4",
        muted: "#434c5e",
        mutedForeground: "#d8dee9",
        accent: "#434c5e",
        accentForeground: "#eceff4",
        destructive: "#bf616a",
        destructiveForeground: "#eceff4",
        border: "#4c566a",
        input: "#4c566a",
        ring: "#88c0d0",
        scrim: Qt.rgba(0.18, 0.2, 0.25, 0.6),
        shadow: Qt.rgba(0, 0, 0, 0.35),
        accents: {
            // A lightened nord11. The palette's own #bf616a reaches only 2.46
            // against this theme's card, which is the one accent in the ten
            // themes that failed the contrast sweep — Nord is a low-contrast
            // palette by design and its red is the place that shows.
            danger: "#d0808a",
            success: "#a3be8c",
            warning: "#ebcb8b",
            info: "#81a1c1",
            volume: "#b48ead",
            backlight: "#ebcb8b",
            apps: "#8fbcbb",
            actions: "#81a1c1",
            shell: "#b48ead",
            emoji: "#d08770",
            dictionary: "#88c0d0",
            theme: "#b48ead"
        }
    })

    readonly property var gruvbox: ({
        background: "#282828",
        foreground: "#ebdbb2",
        card: "#3c3836",
        cardForeground: "#ebdbb2",
        popover: "#3c3836",
        popoverForeground: "#ebdbb2",
        primary: "#d79921",
        primaryForeground: "#282828",
        secondary: "#504945",
        secondaryForeground: "#ebdbb2",
        muted: "#504945",
        mutedForeground: "#a89984",
        accent: "#504945",
        accentForeground: "#ebdbb2",
        destructive: "#cc241d",
        destructiveForeground: "#fbf1c7",
        border: "#504945",
        input: "#504945",
        ring: "#d79921",
        scrim: Qt.rgba(0.16, 0.16, 0.16, 0.6),
        shadow: Qt.rgba(0, 0, 0, 0.4),
        accents: {
            danger: "#fb4934",
            success: "#b8bb26",
            warning: "#fabd2f",
            info: "#83a598",
            volume: "#d3869b",
            backlight: "#fabd2f",
            apps: "#8ec07c",
            actions: "#83a598",
            shell: "#d3869b",
            emoji: "#fe8019",
            dictionary: "#83a598",
            theme: "#d3869b"
        }
    })

    readonly property var rose: ({
        // Rosé Pine proper: base, surface, overlay, then the accent names the
        // palette publishes (love, gold, rose, pine, foam, iris)
        background: "#191724",
        foreground: "#e0def4",
        card: "#1f1d2e",
        cardForeground: "#e0def4",
        popover: "#26233a",
        popoverForeground: "#e0def4",
        primary: "#ebbcba",
        primaryForeground: "#191724",
        secondary: "#26233a",
        secondaryForeground: "#e0def4",
        muted: "#26233a",
        mutedForeground: "#908caa",
        accent: "#403d52",
        accentForeground: "#e0def4",
        destructive: "#eb6f92",
        destructiveForeground: "#191724",
        border: "#403d52",
        input: "#403d52",
        ring: "#ebbcba",
        scrim: Qt.rgba(0.1, 0.09, 0.14, 0.6),
        shadow: Qt.rgba(0, 0, 0, 0.45),
        accents: {
            danger: "#eb6f92",
            success: "#9ccfd8",
            warning: "#f6c177",
            info: "#31748f",
            volume: "#c4a7e7",
            backlight: "#f6c177",
            apps: "#9ccfd8",
            actions: "#31748f",
            shell: "#c4a7e7",
            emoji: "#f6c177",
            dictionary: "#9ccfd8",
            theme: "#ebbcba"
        }
    })

    // ---- the list -----------------------------------------------------------
    //
    // What the launcher's theme mode lists and what the IPC accepts: id, name,
    // dark, tokens.
    //
    // It carried an `icon` and a hand-written `swatch` too, and both are gone.
    // The launcher draws a theme as four bands of its own ramp now (see
    // `paletteFor`), after which nothing read either field — and the swatch in
    // particular was a second description of a theme sitting beside the first,
    // free to disagree with it.
    //
    // Dark, Dim and Light *are* the zinc base under names this repo already
    // used, which is why there is no separate "Zinc" entry duplicating them.
    // The other four shadcn bases join as themselves.
    readonly property var all: [
        { id: "dark",    name: "Dark",     dark: true,
          tokens: root.ramp("zinc", true, 0) },
        { id: "dim",     name: "Dim",      dark: true,
          tokens: root.ramp("zinc", true, 1) },
        { id: "light",   name: "Light",    dark: false,
          tokens: root.ramp("zinc", false, 0) },

        { id: "slate",   name: "Slate",    dark: true,
          tokens: root.ramp("slate", true, 0) },
        { id: "gray",    name: "Gray",     dark: true,
          tokens: root.ramp("gray", true, 0) },
        { id: "neutral", name: "Neutral",  dark: true,
          tokens: root.ramp("neutral", true, 0) },
        { id: "stone",   name: "Stone",    dark: true,
          tokens: root.ramp("stone", true, 0) },

        { id: "nord",    name: "Nord",     dark: true,
          tokens: root.nord },
        { id: "gruvbox", name: "Gruvbox",  dark: true,
          tokens: root.gruvbox },
        { id: "rose",    name: "Rosé",     dark: true,
          tokens: root.rose }
    ]

    // Where an "Auto (wallpaper)" theme would arrive.
    //
    // Nothing generates one yet, and this is the hook rather than the feature:
    // `matugen` is in nixpkgs (4.1.0) and emits Material 3 tonal palettes from
    // an image, so a wallpaper-derived theme is a matter of mapping its output
    // onto the roles above and appending one entry to `all`. **No view would
    // change** — they read roles, and a role does not care whether its value
    // was authored or computed. That separability is the reason these roles
    // were worth adopting even if the colours one day stop being hand-picked.
    //
    // It is deliberately not wired up: generated colour and a repo that
    // explains every number it contains are an awkward pair, and the ask was
    // for properties that can be edited.
    function tokensFor(id: string): var {
        for (let i = 0; i < root.all.length; i++)
            if (root.all[i].id === id)
                return root.all[i].tokens;

        return root.all[0].tokens;
    }

    // What a theme looks like at 22 pixels.
    //
    // Four bands, and they are *derived* rather than picked: the tonal ramp
    // the theme is built from — ground, surface, line — and then the colour
    // it is recognised by. Deriving matters because the alternative was a
    // hand-written `swatch` per entry, which is a second description of the
    // theme sitting beside the first and free to disagree with it. A new
    // theme gets a correct preview without anyone writing one.
    //
    // Ground, line, signature, accent — and the omission is the interesting
    // part. The obvious four are background/card/border/primary, and that was
    // the first attempt; `card` sits one Tailwind step from `background`, so on
    // every grey theme three of the four bands were the same grey and the disc
    // read as a two-tone half-moon rather than as a palette. Dropping the
    // near-duplicate and spending the band on a chromatic accent instead is
    // what makes Slate tell itself apart from Stone at 22 pixels.
    function paletteFor(id: string): var {
        const t = root.tokensFor(id);
        return [t.background, t.border, t.primary, root.accentsFor(id).info];
    }

    // The accents a theme actually wears: the hues resolved against its own
    // tone, with its own literal overrides laid on top. A theme states only
    // what it disagrees with.
    function accentsFor(id: string): var {
        let dark = true;
        for (let i = 0; i < root.all.length; i++)
            if (root.all[i].id === id)
                dark = root.all[i].dark;

        const step = root.accentStep(dark);
        const out = {};

        for (const key in root.accentHues)
            out[key] = Tailwind.step(root.accentHues[key], step);

        const tokens = root.tokensFor(id);
        if (tokens.accents !== undefined)
            for (const key in tokens.accents)
                out[key] = tokens.accents[key];

        return out;
    }
}
