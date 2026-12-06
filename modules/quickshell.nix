{ mkFeature, ... }@args:
mkFeature args {
  name = "quickshell";
  system = { lib, ... }: {
    services.udisks2.enable = lib.mkDefault true;
  };
  user = { pkgs, ... }: {
    packages = with pkgs; [
      cava
      udisks2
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
    };
  };
}
