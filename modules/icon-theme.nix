{ mkFeature, ... }@args:
let
  # The one place the theme is named, as in cursor-theme.nix. It is also the
  # name already sitting in dconf under
  # org.gnome.desktop.interface/icon-theme, set there by hand before the
  # package existed -- so every GTK app was asking for a theme that was not
  # installed and silently falling back to Adwaita. This module is the half
  # that was missing.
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
          # GTK's own fallback, for apps that do not reach the settings portal
          # -- which is what answers for GNOME apps here, reading the dconf
          # value above. The two agree deliberately: a disagreement would show
          # up as Nautilus and a GTK3 dialog disagreeing about an icon.
          settings = pkgs.writeText "settings.ini" ''
            [Settings]
            gtk-icon-theme-name=${theme}
          '';
        in
        {
          # Nautilus is GTK 4; the portals and GTK 3 dialogs read the other.
          #
          # Only settings.ini is claimed here. The gtk.css beside it in each
          # directory is hand-written and unmanaged, and stays that way --
          # core.nix's tmpfiles `r` rule only removes an *empty* directory.
          ".config/gtk-3.0/settings.ini" = settings;
          ".config/gtk-4.0/settings.ini" = settings;
        };
    };
}
