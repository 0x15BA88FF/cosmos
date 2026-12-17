import QtQuick

// One action the shell can offer: what it is called, how it is drawn, and what
// it does. A *node*, not a row — the same object describes an entry in the
// island's actions row, a result in the launcher's actions mode, and, through
// `nodes`, a submenu of further actions.
//
// It is a QObject rather than a plain JS object, and that is the whole point.
// MenuView builds its rows as `{text, run}` literals (`MenuView.appRows`) and
// gets away with it because that array is rebuilt wholesale whenever its inputs
// change. An action cannot work that way: `active: NotificationService.dnd` has
// to stay a live binding, and rebuilding the row on every toggle would destroy
// the press state and the colour animation mid-click. A binding needs a QObject
// to live on, so every node is one.
//
// Nodes carry no state of their own. What a toggle reads and what a trigger
// changes both live in a service — the same rule R-E1 applied to ActionsView,
// and for the same reason: a catalogue entry is a description, and a
// description that owned session state would lose it whenever the catalogue
// was reloaded.
QtObject {
    id: root

    // Dotted, unique and stable: "power", "power.reboot". This is the address
    // `quickshell ipc call actions run power.reboot` uses, and the key a
    // launcher row carries, so renaming one is a user-visible change rather
    // than a refactor.
    //
    // **It mirrors the node's place in the tree**, so a node under "capture" is
    // "capture.something". The island used to *depend* on that — it derived the
    // actions view's navigation path by splitting the id on dots, which is what
    // replaced a hand-written parent map — and now nothing navigates the tree
    // at all: a group is addressed by its own id and expanded in place. The
    // convention stays because a group's id is the readable name of the thing a
    // tile expands, and because the launcher lists children under their
    // parent's label.
    required property string actionId

    // What the action is called. The launcher row's title, and the tooltip
    // unless `tooltip` overrides it.
    property string label: ""

    // Icon name from assets/icons, without the extension.
    property string icon: ""

    // How the action is drawn, and what activating it means:
    //
    //  - "submenu"   — descends into `nodes`. Not runnable.
    //  - "button"    — fires `triggered` on a click.
    //  - "toggle"    — fires `triggered`; `active` shows the state it reads.
    //  - "confirm"   — fires `triggered` only after a completed press-and-hold.
    //  - "cycle"     — steps `value` through `values`, emitting `cycled`.
    //  - "separator" — a divider between groups. Draws nothing, does nothing.
    //  - "custom"    — rendered by `delegate`.
    property string kind: "button"

    // Whether the thing this action controls is currently on. A live binding
    // onto whichever service owns it.
    //
    // A "toggle" shows it as the island's lit circle. A "button" shows it only
    // through `activeIcon` and `accentColor` — which is how the recording and
    // speech buttons already behave: they are one button whose glyph changes
    // with the session, not a toggle you set.
    property bool active: false

    // Icon shown while `active`; "" keeps `icon`. The recording buttons are
    // what this is for — a running recording is a red square, not a lit video
    // glyph.
    property string activeIcon: ""

    // Circle tint while `active`. A fully transparent colour means "use the
    // island's own styling", which for a toggle is the lit white circle and for
    // a button is no change at all. Opt-in by alpha, the same test IconButton
    // uses for `hoverColor`, so a node that does not care never has to name a
    // colour from Config.
    property color accentColor: "transparent"

    // Whether the action can be performed at all. False draws it dim and
    // swallows the click: the action exists and is worth showing, but something
    // it needs is not there — an uninstalled tool (see ToolsService), or a
    // daemon nobody has logged in to.
    //
    // Deliberately distinct from `shown`. Dimming says "this is here but not
    // usable yet", which is the honest answer for a missing screenshot tool;
    // hiding says "this machine has no such hardware", which is the honest
    // answer for a touchpad toggle on a desktop. ControlView draws the same
    // distinction with `interactive` and its hardware-present gates.
    property bool ready: true

    // Whether the action appears at all.
    property bool shown: true

    // Whether anything *draws* this node where its group is drawn.
    //
    // A third kind of absence, and the one the control centre needed. `shown`
    // takes a node out of everything, including the launcher's actions mode and
    // the `actions` IPC; `ready` leaves it visible but dim. Neither says "this
    // control lives somewhere better now" — which is true of every toggle and
    // every action the control centre took over: each has a tile there, and a
    // second copy in a strip would be two controls for one piece of state.
    //
    // It was named for the island's actions row, which is where those second
    // copies used to appear. That row and its view are gone; the flag now reads
    // "the panel draws this one some other way", and the two places that honour
    // it are ControlView's group strips.
    //
    // So the node stays in the catalogue, keeps its id, and stays runnable by
    // name from a keybind, a script or the launcher. `ActionsService.flatten`
    // deliberately ignores it, which is what keeps the launcher's list
    // complete.
    property bool onRow: true

    // Whether the action appears in the launcher's **flat searchable list**.
    //
    // The fourth kind of absence, and the mirror of `onRow`: that one hides a
    // node from the surface that draws its group, this one hides it from the
    // list you reach by typing. A node can be in both, either or neither, and
    // the four together are the whole vocabulary:
    //
    //   shown   gone from everything
    //   ready   there, dim, and inert
    //   onRow   the panel draws it some other way
    //   listed  the launcher's actions mode does not offer it
    //
    // What it is for: an *option* of an action is not an action. "Shoot
    // region", "Shoot fullscreen", "Shoot window" and "Screenshot timer" are
    // four ways of configuring one thing, and listing them beside "Screenshot"
    // makes a search for it return five rows where one is wanted — four of
    // which only make sense once you are already looking at the control. They
    // belong in the group behind the tile's chevron, which is exactly where
    // they are.
    //
    // Running one by id is unaffected, deliberately: `actions run
    // capture.screenshot.region` still works and three keybinds depend on it.
    // This is about what the launcher *offers*, not about what exists.
    property bool listed: true

    // Whether running this takes the island away with it.
    //
    // True for the actions that *own the screen* once they start: the
    // screenshot and the recorder (which would otherwise photograph the
    // panel that launched them), OCR and the colour picker (which hand the
    // pointer to slurp), and the power actions (which end the session the
    // panel is part of).
    //
    // False for everything that leaves you looking at the result — a toggle
    // you may want to flip twice, a radio inside a group, a submenu. The
    // test is not "is this important" but "is the island in the way now".
    //
    // ActionsService acts on this, not this file: a node is data, and the
    // waiting that has to happen between hiding and running belongs with the
    // thing that runs it.
    property bool dismiss: false

    // Tooltip text; "" falls back to `label`. A separate property because
    // several tooltips name the state rather than the action ("Performance
    // mode: Balanced"), and that has to stay a binding.
    property string tooltip: ""

    // One line of detail for the launcher row, under the title.
    property string hint: ""

    // Extra words the launcher's actions mode will match on, space separated
    // and never shown anywhere.
    //
    // The search reads the label, the group and the id — which means an action
    // is only findable under the name the catalogue happened to give it.
    // Measured on this one: dictation is labelled "Speech to text", so typing
    // "dictate" returned nothing at all, even though the word is sitting right
    // there in the action's own hint. The hint is deliberately not searched —
    // it is a sentence, and matching substrings of sentences makes "the" match
    // half the catalogue — so the words worth finding a thing by are listed
    // here instead of inferred.
    //
    // Only for genuine synonyms. This is not a place to repeat the label.
    property string keywords: ""

    // ---- cycle nodes -----------------------------------------------------

    // The values a cycle steps through, in order, wrapping at the end.
    property var values: []

    // The value currently held, read from the service that owns it.
    property var value: null

    // Optional function(value) -> string for a cycle's label. Without one the
    // value is printed as-is. The capture delays are what this is for: 0 reads
    // "off" rather than "0".
    property var valueText: null

    // ---- custom nodes ----------------------------------------------------

    // Renderer for a "custom" node, handed the node itself as `node`.
    //
    // The escape hatch, and it is here because a case for it is already known:
    // the audio recording row is to grow a live waveform, which is not a button
    // of any kind. Without somewhere for that to go it would be hardcoded
    // beside the catalogue, and the island would have two action systems
    // instead of one.
    property Component delegate: null

    // ---- children --------------------------------------------------------

    // A submenu's own actions. Declared as children, so a group reads as one:
    //
    //     IslandAction {
    //         actionId: "power"; kind: "submenu"
    //         IslandAction { actionId: "power.lock"; ... }
    //     }
    //
    // Typed as QtObject rather than IslandAction because a type cannot name
    // itself in its own property declaration.
    default property list<QtObject> nodes

    // Whether activating this node performs something, as opposed to
    // navigating or drawing a divider. The launcher lists exactly these.
    readonly property bool runnable:
        root.kind !== "submenu" && root.kind !== "separator"

    // Fired by a click, a completed hold, or `ipc call actions run <id>`.
    signal triggered()

    // Fired by a cycle node with the value it has moved to.
    signal cycled(var value)

    // Step a cycle to its next value. Lives here rather than in the control so
    // that the IPC and the keyboard reach the same code the pointer does.
    function advance(): void {
        const options = root.values ?? [];
        if (options.length === 0)
            return;

        const at = options.indexOf(root.value);
        root.cycled(options[(at + 1) % options.length]);
    }

    // Perform the action, whatever kind it is. One entry point, so no caller
    // has to know which kind it is holding.
    function perform(): void {
        if (!root.ready || !root.shown)
            return;

        if (root.kind === "cycle")
            root.advance();
        else if (root.runnable)
            root.triggered();
    }
}
