pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Definitions for the launcher's dictionary mode, out of WordNet.
//
// Offline, like every other mode in the launcher: `wn` is a local binary over
// a local database, so a definition costs no network and arrives on a train.
// A web dictionary would have been fewer lines and a worse mode — a row that
// resolves on one keystroke and spins on the next is not a readout, and a
// launcher that waits on someone else's server is a launcher that sometimes
// does not work.
//
// Two halves, and they are backed differently on purpose:
//
//  - the *definitions* are a subprocess per word, which is the opposite of
//    what EmojiService does next door. The difference is what the two modes
//    are for: emoji-test.txt is 5,500 lines and browsing all of them *is* the
//    emoji mode, while WordNet's four data files are 36MB of synsets nobody
//    wants listed — a dictionary is asked one word at a time. Parsing 36MB in
//    here to answer "define cosmos" would cost a second of the UI thread and
//    then hold the lot for the session.
//
//  - the *search* is a list held in memory, because it has to be: `wn` knows
//    a headword or nothing, so a misspelling is an empty answer from it, and
//    ranking the typed text against the words that exist is the only way to
//    offer the one that was meant. That list is the index files' first column
//    — 1.8MB against the 36MB behind it, which is what makes the one
//    affordable where the other is not.
Singleton {
    id: root

    // Normalised word -> its senses, in WordNet's order, as
    //   { pos, synonyms, definition, examples }
    //
    // A word WordNet does not know is cached as an *empty array*, and that is
    // the point of caching at all: an empty array is "asked, nothing there",
    // `undefined` is "not asked yet", and the launcher says something
    // different for each. Without the distinction every half-typed word would
    // read as a word that does not exist.
    property var senses: ({})

    // The keys of `senses`, oldest first, which is what makes the cache
    // boundable — see `remember`.
    property var cached: []

    // Enough for a session's worth of looking things up. The cap is not about
    // memory (a sense is two short strings) but about honesty: entries land
    // here per keystroke that survived the debounce, and most of those are
    // prefixes of a word rather than words.
    readonly property int maxCached: 120

    // Enough synonyms to fill a row's subtitle and not one more — see `parts`
    readonly property int maxPreviewTerms: 8

    // The word the launcher is asking about, normalised, or "" when the
    // dictionary mode is not the surface on screen.
    //
    // A property watching the launcher rather than a call from it, which is
    // what WindowsService does with the Hyprland events it wants while the
    // window mode is up. The query changes on every keystroke and from four
    // other paths besides — a mode change, back, Tab, the `launcher query`
    // IPC — and a lookup kicked off from each would be the same two lines
    // written five times, with the fifth one forgotten.
    readonly property string asked:
        IslandService.launcherOpen && LauncherService.mode === "dictionary"
            ? root.normalise(LauncherService.query) : ""

    // The word a subprocess is out for, "" when none is.
    property string inFlight: ""

    // The word the last subprocess was started for. Kept past its exit, so
    // whichever of stdout and exit arrives first can say what the output was
    // about — see the Process below.
    property string lastWord: ""

    // Whether an answer is on its way: the debounce still counting, or `wn`
    // actually running. The mode's empty state says "looking up" rather than
    // "no entry" while this holds, because the two are one keystroke apart
    // and declaring a word nonexistent before asking is the kind of lie that
    // gets believed.
    readonly property bool busy: root.inFlight !== "" || debounce.running

    // `wn` is not installed. Asked of ToolsService rather than discovered by
    // running it, for the reason every other optional tool is: a mode that
    // reports "no entry for dog" because the binary is absent is indis-
    // tinguishable from one that looked and found nothing.
    readonly property bool missing: ToolsService.probed && !ToolsService.has("wn")

    // stderr of the last lookup, "" when it had none. `wn` is quiet on a
    // successful run and loud about a database it cannot open, so a non-empty
    // string here means the install is broken rather than the word unknown.
    property string lastError: ""

    // What the launcher gates the mode's empty state on. Both halves clear
    // themselves — a rebuild that installs the package, a lookup that works —
    // so neither outlives the problem it describes.
    readonly property bool unavailable: root.missing || root.lastError !== ""

    // Kept for `launcher state`: by the time a lookup has failed there is one
    // line of empty state on screen and nowhere to print an exit code.
    property int lastExit: -1

    // ---- the headword index ---------------------------------------------
    //
    // Every word WordNet knows, as a flat array — 147,000 of them, which is
    // what makes the search fuzzy: `wn` answers for a headword or not at all,
    // so "definately" and "dictionry" are nothing to it. Ranking the typed
    // text against the real list of words is the only way to answer with the
    // word that was meant.
    //
    // The *index* is affordable where the data is not, which is the whole
    // reason this is a list of words and not a parse of WordNet: the four
    // index files' first column is 1.8MB of text, against 36MB of synsets
    // behind it. `sort -u` in the subprocess rather than here, because it is
    // one line of shell and a dedupe of 147k strings in QML is not.
    //
    // Loaded once per session on first entry into the mode, like
    // CommandService's PATH scan — nothing needs it until someone misspells
    // something.
    property var lemmas: []

    property bool indexLoaded: false
    property bool indexLoading: false

    // Shortest query that is worth matching loosely. A one- or two-letter
    // query gets prefix matches only: "a" is a prefix of ten thousand words
    // and a substring of a hundred thousand, and suggesting "banana" for it
    // would be noise with a sort behind it.
    readonly property int minLooseQuery: 3
    readonly property int minFuzzyQuery: 4

    // Lowercased, trimmed, inner runs of whitespace collapsed — and nothing
    // that cannot be a headword allowed through at all.
    //
    // The guard is not about shell safety; the word is an argv entry and
    // never a shell word. It is about not forking for input that has no
    // answer: "2+2", ":-)" and a half-pasted URL are all things that end up
    // in a launcher field, and each one would otherwise be a process that
    // prints nothing. WordNet headwords are letters, digits, and the
    // apostrophes, dots, hyphens and spaces inside names like "o'clock",
    // "u.s.a." and "hot dog".
    function normalise(text) {
        const word = String(text ?? "").toLowerCase().trim()
            .replace(/\s+/g, " ");

        if (word === "" || word.length > 64)
            return "";

        return /^[a-z0-9][a-z0-9 '._-]*$/.test(word) ? word : "";
    }

    // The senses of a word: [] both when it has none and when it has not been
    // looked up yet, which the caller tells apart with `known`.
    //
    // Pure, and that is deliberate — it reads the cache and starts nothing.
    // Its caller is the `results` binding in LauncherService, where a lookup
    // would be a side effect of evaluating a property.
    function definitions(word) {
        const key = root.normalise(word);
        const rows = key !== "" ? root.senses[key] : undefined;

        return rows !== undefined ? rows : [];
    }

    // The word's parts of speech, in the order WordNet prints them (noun,
    // verb, adjective, adverb), as
    //   { pos, count, preview }
    //
    // This is what the launcher lists, and the senses themselves are what one
    // of those rows *opens* — the split the mode is built on. A word is two
    // questions, and they are different sizes: "is this a noun or a verb
    // here" is a list, and "what does it mean" is a page. Answering the
    // second one in the first one's rows was the first shape this mode had,
    // and it put four elided sentences on screen where you wanted two words.
    //
    // `preview` is the synonyms of this part of speech's senses, in order,
    // with the word itself dropped — it is the one thing a row can say about
    // the meanings behind it in the space of a subtitle. Capped, because the
    // row elides anyway and building a 40-term string to throw away is work
    // for nothing.
    function parts(word) {
        const senses = root.definitions(word);
        const key = root.normalise(word);
        const order = [];
        const groups = {};

        for (let i = 0; i < senses.length; i++) {
            const pos = senses[i].pos;

            if (groups[pos] === undefined) {
                groups[pos] = { pos: pos, count: 0, terms: [] };
                order.push(pos);
            }

            const group = groups[pos];
            group.count += 1;

            if (group.terms.length >= root.maxPreviewTerms)
                continue;

            const terms = String(senses[i].synonyms).split(", ");

            for (let t = 0; t < terms.length; t++) {
                const term = terms[t].trim();

                if (term === "" || term === key
                        || group.terms.indexOf(term) >= 0
                        || group.terms.length >= root.maxPreviewTerms)
                    continue;

                group.terms.push(term);
            }
        }

        return order.map(pos => ({
            pos: pos,
            count: groups[pos].count,
            preview: groups[pos].terms.join(", ")
        }));
    }

    // Every sense of a word in one part of speech, in WordNet's order — the
    // commonest first, which is the order a dictionary numbers them in. What
    // the entry panel prints.
    function sensesFor(word, pos) {
        return root.definitions(word).filter(sense => sense.pos === pos);
    }

    // ---- fuzzy search ---------------------------------------------------

    // Words like the one that was typed, best first, never including the word
    // itself — that one has its own rows above these.
    //
    // This is what makes the mode usable for the word you cannot spell, which
    // is half of what a dictionary is for. `wn` has no part in it: it answers
    // for a headword or not at all, so the correction has to happen before it
    // is asked.
    function suggest(query, limit) {
        const needle = root.normalise(query);
        const all = root.lemmas.length;

        if (needle === "" || all === 0)
            return [];

        const scored = [];

        for (let i = 0; i < all; i++) {
            const lemma = root.lemmas[i];
            const score = root.matchScore(lemma, needle);

            if (score >= 0)
                scored.push({ word: lemma, score: score, length: lemma.length });
        }

        // Then the shortest, then alphabetical: at equal closeness the
        // shorter word is the one nearer to what was typed, and the rest is
        // stable so the same query always gives the same list.
        scored.sort((a, b) => a.score - b.score
            || a.length - b.length
            || (a.word < b.word ? -1 : a.word > b.word ? 1 : 0));

        const max = (limit === undefined || limit === null || limit <= 0)
            ? scored.length : Math.min(limit, scored.length);
        const out = [];

        for (let i = 0; i < max; i++)
            out.push(scored[i].word);

        return out;
    }

    // How close one headword is to what was typed. Lower is better; -1 is not
    // a match at all.
    //
    // The order of the bands is the whole design, and it was wrong the first
    // time: a loose subsequence match ranked *above* a one-typo match, so
    // "recieve" answered with "protective cover" (it contains r,e,c,i,e,v,e in
    // order) and left "receive" below the fold. A word one keystroke away from
    // what you typed is a better guess than a long word that happens to
    // contain your letters, so the typo bands come first.
    //
    // The length gates are what keep this cheap enough to run over 147,000
    // words on a keystroke: ~20ms, and the debounce means a word costs one
    // pass and not ten.
    function matchScore(lemma, needle) {
        // The word itself is not a suggestion — its senses are already the
        // rows above
        if (lemma === needle)
            return -1;

        if (lemma.startsWith(needle))
            return 0;

        if (needle.length >= root.minLooseQuery) {
            // The start of a word *inside* a phrase: "dog" should reach "hot
            // dog" ahead of "endogamy"
            if (lemma.indexOf(" " + needle) >= 0)
                return 1;
            if (lemma.indexOf(needle) >= 0)
                return 2;
        }

        // One keystroke wrong: a substituted letter or two swapped. Same
        // length and same first letter, which is what makes it a test over a
        // handful of words rather than a distance matrix over all of them.
        if (lemma.length === needle.length && lemma.charAt(0) === needle.charAt(0)
                && root.typoDistance(needle, lemma) > 0)
            return 3;

        if (needle.length >= root.minFuzzyQuery) {
            // A letter missed out: "dictionry" is "dictionary" with a gap.
            // Capped at twice the length, or every long phrase containing the
            // letters in order comes back.
            if (lemma.length <= needle.length * 2
                    && root.subsequence(needle, lemma))
                return 4;

            // A letter too many: the typed text contains the word. The length
            // floor is what keeps single letters out — every word is a
            // subsequence of something with "a" in it.
            if (lemma.length >= needle.length - 2 && lemma.length >= root.minFuzzyQuery
                    && root.subsequence(lemma, needle))
                return 5;
        }

        return -1;
    }

    // Whether `needle`'s letters appear in `text` in order, gaps allowed
    function subsequence(needle, text) {
        let at = 0;

        for (let i = 0; i < text.length && at < needle.length; i++) {
            if (text.charAt(i) === needle.charAt(at))
                at += 1;
        }

        return at === needle.length;
    }

    // For two strings of the same length: 1 if they differ by one letter, 2 if
    // by one swap of adjacent letters, 0 otherwise.
    //
    // Deliberately not a Levenshtein distance. These two mistakes are nearly
    // all of what typing a word wrong *is* ("seperate", "recieve"), they cost
    // one pass over the word, and a real distance matrix over 147,000 of them
    // would cost a visible pause on every keystroke to catch the rest.
    function typoDistance(a, b) {
        let at = -1;

        for (let i = 0; i < a.length; i++) {
            if (a.charAt(i) === b.charAt(i))
                continue;

            if (at >= 0) {
                // A second difference is only forgiven when it is the first
                // one's other half: the two letters swapped, and the rest of
                // the word equal.
                if (at !== i - 1 || a.charAt(at) !== b.charAt(i)
                        || a.charAt(i) !== b.charAt(at))
                    return 0;

                for (let j = i + 1; j < a.length; j++) {
                    if (a.charAt(j) !== b.charAt(j))
                        return 0;
                }

                return 2;
            }

            at = i;
        }

        return at < 0 ? 0 : 1;
    }

    // Whether this word has been asked about, however it turned out
    function known(word) {
        const key = root.normalise(word);

        return key !== "" && root.senses[key] !== undefined;
    }

    // Ask WordNet, at most one process at a time.
    //
    // A word typed while a lookup is out does not queue: that one finishes
    // and `onExited` asks for whatever is wanted *then*, which in a field
    // being typed into is the only word that still matters.
    function start() {
        const word = root.asked;

        if (word === "" || root.missing || lookup.running)
            return;

        // Already answered. Checked here as well as in `onAskedChanged`
        // because this also runs from the exit handler, by which point the
        // word wanted may be one that came back earlier in the session.
        if (root.senses[word] !== undefined)
            return;

        root.inFlight = word;
        root.lastWord = word;

        // `-over` is WordNet's overview: every sense the word has, in every
        // part of speech it has one in, which is exactly a dictionary entry.
        //
        // No shell and no WNHOME: the binary carries the path to its own
        // database (nixpkgs builds it with the store path compiled in), so
        // the word is argv and the lookup needs no path at all. Only the
        // fuzzy index below has to know where the files are, and only
        // because `wn` will not read them out.
        lookup.command = ["wn", word, "-over"];
        lookup.running = true;
    }

    // Called when the mode is entered — LauncherService.prepareMode, like the
    // emoji data and the PATH scan.
    //
    // It loads the headword index, and — the reason it exists rather than
    // being a line in `loadIndex` — it is the one place anything is retried:
    // the probe for the binary, the error `unavailable` is standing on, and
    // an index read that came back empty. Nothing else lifts any of those, so
    // without this a shell that started before the package did would call the
    // dictionary unavailable until it was restarted. Once per mode entry is
    // the right rate for all three, because a rebuild is what fixes them.
    function prepare() {
        root.lastError = "";

        if (!ToolsService.probed || root.missing)
            ToolsService.refresh();

        // The retry for a failed index read, which is marked loaded either
        // way so that a failure is not re-run on every keystroke. Once per
        // mode entry is the right rate for it: a rebuild is what fixes this.
        if (root.indexLoaded && root.lemmas.length === 0)
            root.indexLoaded = false;

        root.loadIndex();
        root.start();
    }

    // Read the headword index, once per session.
    //
    // One `sh -c` rather than four FileViews and a merge in here: the four
    // index files are 25MB of which only the first column is wanted, the
    // license header at the top of each has to go, and the result has to be
    // deduplicated across them. `cut`, `grep` and `sort -u` are one line and
    // 0.2 seconds in another process; the same thing in QML is a megabyte of
    // string churn on the UI thread.
    //
    // The `grep` is the same shape `normalise` allows, which is what keeps the
    // two agreeable: WordNet has 33 entries with characters outside it, and a
    // suggestion this service would refuse to look up is a row that does
    // nothing. Underscores become spaces because that is how the words are
    // written everywhere but in the file — and `wn` takes either.
    function loadIndex() {
        if (root.indexLoaded || root.indexLoading)
            return;

        root.indexLoading = true;

        index.command = ["sh", "-c",
            'cut -d" " -f1 "$1"/index.noun "$1"/index.verb "$1"/index.adj '
                + '"$1"/index.adv | grep -x "[a-z0-9][a-z0-9_\'.-]*" | tr "_" " " '
                + '| sort -u',
            "sh", Config.wordnetDictDir];
        index.running = true;
    }

    // WordNet's overview format, which is written to be read rather than
    // parsed:
    //
    //   Overview of noun dog
    //
    //   The noun dog has 7 senses (first 1 from tagged texts)
    //
    //   1. (42) dog, domestic dog, Canis familiaris -- (a member of the genus
    //   Canis ...; "the dog barked all night")
    //
    // Four things are taken out of it: the part of speech from the "Overview
    // of" header, the synonyms before the " -- ", and the gloss in the
    // parentheses after it — split into the definition and the usage
    // examples, which WordNet keeps in those same parentheses behind a "; "
    // and in quotes. The entry panel prints them on their own line under the
    // definition, so they are worth separating rather than leaving inside it.
    //
    // The "(42)" is a tagged-text frequency and is dropped: a definition that
    // opens with a stray number reads as a numbered list that lost its order.
    function parse(text) {
        const lines = String(text ?? "").split("\n");
        const out = [];

        let pos = "";

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line === "")
                continue;

            // "Overview of adj good" — every sense below this one is an
            // adjective, until the next header
            if (line.startsWith("Overview of ")) {
                pos = root.partOfSpeech(line.slice(12).split(" ")[0]);
                continue;
            }

            // A sense line, or one of the "The noun dog has 7 senses" counts
            // between the headers and them
            const numbered = /^\d+\.\s+(.*)$/.exec(line);
            if (numbered === null)
                continue;

            let body = numbered[1];

            const tagged = /^\(\d+\)\s+(.*)$/.exec(body);
            if (tagged !== null)
                body = tagged[1];

            const dashes = body.indexOf(" -- ");
            if (dashes < 0)
                continue;

            const synonyms = body.slice(0, dashes).trim();
            let gloss = body.slice(dashes + 4).trim();

            // One layer of parentheses, and only the outer one: a gloss may
            // open with a domain label — "(mathematics) an abstract
            // collection of numbers" — which belongs in the definition
            if (gloss.startsWith("(") && gloss.endsWith(")"))
                gloss = gloss.slice(1, -1).trim();

            // Cut at the first quoted clause. `> 0` rather than `>= 0`, so a
            // gloss that is nothing but an example keeps it as its definition
            // instead of becoming an empty one.
            let examples = "";

            const quoted = gloss.indexOf('; "');
            if (quoted > 0) {
                examples = gloss.slice(quoted + 2).trim();
                gloss = gloss.slice(0, quoted).trim();
            }

            if (gloss === "")
                continue;

            out.push({
                pos: pos,
                synonyms: synonyms,
                definition: gloss,
                examples: examples
            });
        }

        return out;
    }

    // WordNet's own abbreviations, spelled out. It prints "adj" and "adv"
    // because its output is a column of text in a terminal; a row with one
    // line to spend on "what kind of word is this" can afford the word.
    function partOfSpeech(token) {
        if (token === "adj")
            return "adjective";
        if (token === "adv")
            return "adverb";

        return token;
    }

    // Add a word's senses to the cache, dropping the oldest once it is full.
    //
    // A fresh object rather than a mutated one, because the launcher's result
    // list is a binding on this: assigning the same object back is not a
    // change QML has to notice.
    function remember(word, rows) {
        const keys = root.cached.slice();
        const next = {};

        for (let i = 0; i < keys.length; i++)
            next[keys[i]] = root.senses[keys[i]];

        if (next[word] === undefined)
            keys.push(word);

        next[word] = rows;

        while (keys.length > root.maxCached)
            delete next[keys.shift()];

        root.cached = keys;
        root.senses = next;
    }

    // A keystroke lands here. The lookup waits for the typing to stop, so
    // "dictionary" is one process rather than ten — see
    // Config.dictionaryLookupDelay.
    onAskedChanged: {
        if (root.asked === "" || root.senses[root.asked] !== undefined) {
            // Nothing to ask, or an answer already in hand. Stopped rather
            // than left running, or the timer would fire for a word that has
            // since been backspaced away.
            debounce.stop();
            return;
        }

        debounce.restart();
    }

    Timer {
        id: debounce

        interval: Config.dictionaryLookupDelay
        onTriggered: root.start()
    }

    Process {
        id: index

        stdout: StdioCollector {
            onStreamFinished: {
                const words = String(text || "").split("\n");
                const out = [];

                for (let i = 0; i < words.length; i++) {
                    if (words[i] !== "")
                        out.push(words[i]);
                }

                root.lemmas = out;
                root.indexLoaded = true;
                root.indexLoading = false;
            }
        }

        onExited: function (exitCode, exitStatus) {
            // A failed read leaves the index empty and the mode exact-only,
            // which is a mode that still works rather than one that is down:
            // `wn` is what answers a word, and this only helps find which word
            // to ask about. Marked loaded either way, so it is not retried on
            // every keystroke — `prepare` is the retry, once per mode entry.
            root.indexLoading = false;
            root.indexLoaded = true;
        }
    }

    Process {
        id: lookup

        stdout: StdioCollector {
            // The output is attributed to `lastWord` rather than `inFlight`,
            // and the exit handler below also answers the word if this has
            // not. Between the two there is exactly one answer per lookup
            // whichever arrives first — and the order is worth not depending
            // on, because a word left unanswered is a word `start` would ask
            // about again, which is a fork per keystroke in a loop.
            onStreamFinished: {
                if (root.lastWord !== "")
                    root.remember(root.lastWord, root.parse(text));
            }
        }

        stderr: StdioCollector {
            onStreamFinished: root.lastError = String(text || "").trim()
        }

        // `exitCode` here is **the number of senses found**, not a status:
        // `wn dog -over` exits 8, `wn good -over` exits 27, and a word that
        // is not in WordNet exits 0. So nothing reads it as success or
        // failure — a broken install is stderr (above) or a missing binary
        // (ToolsService) — and it is published only because `launcher state`
        // is the one place a lookup can be watched at all.
        //
        // Both parameters are declared even though one is read, as
        // KanataService does: naming only `exitCode` leaves exitStatus's type
        // unresolved and qmllint says so.
        onExited: function (exitCode, exitStatus) {
            const word = root.inFlight;

            root.inFlight = "";
            root.lastExit = exitCode;

            // The fallback half of the pair described above: a word whose
            // output never reached the collector is still answered, with the
            // nothing that is on the screen anyway.
            if (word !== "" && root.senses[word] === undefined)
                root.remember(word, []);

            // Whatever is wanted now, which after a few more keystrokes is
            // not the word that just came back
            root.start();
        }
    }

    IpcHandler {
        target: "dictionary"

        // quickshell ipc call dictionary entry <word> — what the parse made
        // of a word, which is otherwise unreadable: the launcher elides a
        // definition to three lines and a synonym list to one.
        //
        // It starts nothing (see `definitions`), so a word the launcher has
        // not asked about comes back empty rather than being looked up here.
        // The lookups belong to the mode that is on screen.
        function entry(word: string): string {
            return JSON.stringify(root.definitions(word));
        }

        // quickshell ipc call dictionary suggest <word> — the fuzzy match's
        // own answer, which is the only way to see the ranking rather than
        // the eight rows of it that fit
        function suggest(word: string): string {
            return JSON.stringify(root.suggest(word, 20));
        }

        function state(): string {
            return JSON.stringify({
                asked: root.asked,
                busy: root.busy,
                looking: root.inFlight,
                cached: root.cached.length,
                indexLoaded: root.indexLoaded,
                indexWords: root.lemmas.length,
                missing: root.missing,
                unavailable: root.unavailable,
                lastWord: root.lastWord,
                lastExit: root.lastExit,
                lastError: root.lastError
            });
        }
    }
}
