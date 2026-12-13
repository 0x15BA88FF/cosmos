{ mkFeature, ... }@args:
let
  # The one place the theme is named, as in cursor-theme.nix.
  theme = "Papirus-Dark";
in
mkFeature args {
  name = "icon-theme";

  user =
    { pkgs, ... }:
    {
      # Lands in /etc/profiles/per-user/$USER/share/icons, which NixOS puts on
      # XDG_DATA_DIRS, so GTK resolves the theme by name without anything in
      # $HOME pointing at it.
      packages = [ pkgs.papirus-icon-theme ];

      files =
        let
          # GTK reads the icon theme from settings.ini. gsettings would be the
          # other route and is not available here: there is no dconf daemon in
          # this session, and `gsettings` is not installed.
          settings = pkgs.writeText "settings.ini" ''
            [Settings]
            gtk-icon-theme-name=${theme}
          '';
        in
        {
          # GTK 3 and GTK 4 read their own copy. Nautilus is GTK 4; Thunar and
          # the portals are GTK 3, so both are wanted.
          #
          # Only settings.ini is claimed here. The gtk.css beside it in each
          # directory is hand-written and unmanaged, and stays that way.
          ".config/gtk-3.0/settings.ini" = settings;
          ".config/gtk-4.0/settings.ini" = settings;
        };
    };
}
