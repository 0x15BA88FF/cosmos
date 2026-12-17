{ mkFeature, ... }@args:
mkFeature args {
  name = "quickshell";
  system = { lib, ... }: {
    services.udisks2.enable = lib.mkDefault true;

    # The lock screen's PAM stack: /etc/pam.d/cosmos-lock, which is the name
    # files/quickshell/lock/services/Auth.qml gives its PamContext.
    #
    # An empty attrset is the whole declaration — the default stack is `unix`
    # auth, which verifies against /etc/shadow through the setuid
    # `unix_chkpwd` helper and therefore works from an unprivileged client. The
    # lock is not setuid and must not become so.
    #
    # Declaring it is not optional in the way an unused PAM service would be.
    # A missing stack does not mean "no stack": PAM falls through to
    # /etc/pam.d/other, which on NixOS is `pam_deny` for auth, so the lock
    # would take the session and then refuse every correct password. That is
    # not a hypothetical — it is what /etc/pam.d/hyprlock not existing did to
    # the Hyprland session before this commit (see modules/hyprland.nix).
    security.pam.services.cosmos-lock = { };
  };
  user =
    { pkgs, ... }:
    let
      # whisper.cpp's medium English model, from the upstream release on
      # Hugging Face. 1.4GB, so it is fetched once into the store and linked,
      # never vendored into this repo.
      #
      # The hash is the file's own sha256, which Hugging Face publishes in the
      # `x-linked-etag` header of a HEAD request against the resolve URL — so
      # it was read without downloading the file to compute it.
      #
      # medium.en rather than medium: English-only models are meaningfully
      # more accurate at the same size and this shell dictates in English. See
      # Config.whisperModel for the other half of that choice.
      whisperModel = pkgs.fetchurl {
        url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.en.bin";
        hash = "sha256-zDfpNHgzjsdwAoGnrDChASiSnrj0J92i6GX6qPbaQ1Y=";
      };
    in
  {
    packages = with pkgs; [
      cava
      # whisper.cpp, for dictation. `whisper-stream` is the binary that
      # matters: it captures the default input and prints a block of text per
      # utterance, which is what DictationService parses. The rest of the
      # package comes along with it.
      whisper-cpp
      udisks2
      # curl, for the clock panel's weather page: WeatherService shells out to
      # it for one Open-Meteo request every fifteen minutes. A Quickshell
      # singleton has no networking of its own worth relying on, and every
      # other outside fact in this shell already arrives through a Process.
      #
      # Listed even though curl is on practically every system: the shell is
      # declared here and a dependency that happens to be installed is not a
      # dependency that is declared.
      curl
      # WordNet, for the launcher's dictionary mode: `wn <word> -over` is one
      # local process over a local database, so a definition needs no network.
      #
      # A package rather than a linked data file, unlike the emoji names
      # below, because the data is only useful through the binary that indexes
      # it — 36MB of synsets across four files, which is not something to
      # parse in QML. The binary carries the path to its own database, so
      # nothing here has to point it at one.
      wordnet
      # notify-send, for the clock panel's timers and alarms: an alert that
      # only exists inside the island is one you miss while looking at
      # something else, and this shell *is* the notification daemon — so a
      # notification it sends comes straight back to it as a toast, and would
      # also reach any other daemon that replaced it.
      libnotify
      qt6.qtsvg
      quickshell
      qt6.qt5compat
      qt6.qtwayland
      qt6.qtmultimedia
      qt6.qtimageformats
      adwaita-icon-theme
    ];
    files = {
      ".config/quickshell/default" = ../files/quickshell/default;

      # The lock screen: a second Quickshell *configuration* rather than a
      # module of the first, which shell.qml there explains — ext-session-lock
      # is fail-secure, so a lock sharing a process with the island would let
      # an island reload strand the session with no way back but a TTY.
      #
      # Started as `quickshell -n -c lock` by whichever idle daemon is running
      # (modules/hyprland.nix, modules/sway.nix). It speaks the generic
      # protocol, so it is one lock for both compositors rather than the
      # hyprlock/swaylock pair it replaces.
      ".config/quickshell/lock" = ../files/quickshell/lock;

      "Pictures/Wallpapers" = ../files/quickshell/wallpapers;

      # Emoji names for the launcher's emoji mode, from the Unicode
      # distribution rather than a list kept here: emoji-test.txt carries every
      # fully-qualified sequence with its CLDR name and its group/subgroup,
      # which is exactly the search index wanted, and it tracks the standard
      # instead of whatever was current when someone typed it out.
      #
      # Linked rather than added to packages because it is pure data with no
      # binaries. core.nix leaves sources outside the repo as store paths, so
      # this stays read-only even in liveFilesRoot mode — which is correct, as
      # nothing should be editing it.
      ".local/share/cosmos/emoji-test.txt" =
        "${pkgs.unicode-emoji}/share/unicode/emoji/emoji-test.txt";

      # WordNet's database, for the dictionary mode's *fuzzy* search only —
      # the definitions come from the `wn` binary above, which carries this
      # path compiled in and is handed nothing from here.
      #
      # What the shell wants out of it is the first column of the four index
      # files: the 147,000 words WordNet knows, which is the list a
      # misspelling is ranked against. `wn` cannot answer that — it knows a
      # headword or nothing — so the only way to suggest the word that was
      # meant is to read the index, and the only way to read it is to know
      # where it is.
      #
      # A link rather than a second copy: it is the same store path the
      # package already brings in, so this costs a symlink and nothing else.
      ".local/share/cosmos/wordnet/dict" = "${pkgs.wordnet}/dict";

      # The dictation model, where Config.whisperModel looks for it. A link to
      # the store path above, so the 1.4GB exists once and this costs nothing.
      #
      # Linked rather than passed to whisper-stream as a store path directly,
      # for the same reason WordNet is: the shell should name a stable path it
      # can test for, not a hash that changes whenever the pin moves. A
      # session started before the first rebuild finds nothing there and says
      # so through `ipc call dictation state` rather than failing silently.
      ".local/share/cosmos/whisper/ggml-medium.en.bin" = whisperModel;
    };
  };
}
