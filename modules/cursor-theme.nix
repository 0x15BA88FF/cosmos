{ mkFeature, ... }@args:
let
  # The one place the theme is named. The session variable and the X11
  # fallback both read from here, so the two cannot drift apart.
  theme = "Bibata-Modern-Ice";
  size = 24;
in
mkFeature args {
  name = "cursor-theme";

  # P2(c): a session variable is only reachable through the system layer
  # without Home Manager, and the `default` fallback theme is a system
  # package by construction. The cursors themselves are a user package.
  system = _: {
    environment.sessionVariables = {
      XCURSOR_THEME = theme;
      XCURSOR_SIZE = toString size;
    };

    # X11 and XWayland clients ask for the theme named `default` and follow
    # whatever it inherits; they never read XCURSOR_THEME. NixOS already puts
    # every profile's share/icons on XCURSOR_PATH, so naming the theme is
    # enough to resolve it out of the user profile below.
    xdg.icons.fallbackCursorThemes = [ theme ];
  };

  user =
    { pkgs, ... }:
    {
      packages = [ pkgs.bibata-cursors ];
    };
}
