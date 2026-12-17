{ mkFeature, ... }@args:
mkFeature args {
  name = "hyprland";
  system = { cfg, pkgs, lib, config, ... }: {
    programs.hyprland.enable = true;

    # Where hyprland.lua looks for its plugins.
    #
    # A plugin is loaded by absolute path, and a Nix store path cannot be
    # written into files/hyprland/hyprland.lua -- that file is static data, not
    # a template. So the path arrives as environment instead: the lua reads
    # this variable and loads what it finds under it, which keeps the config
    # free of a hash that changes on every rebuild of the plugin.
    #
    # `symlinkJoin` rather than the single package because this is a plugin
    # *directory*: a second plugin is another line in the list and no change to
    # the config. It is also the one documented way of doing this on NixOS that
    # does not route through hyprpm -- and hyprpm would want to compile the
    # plugin against Hyprland at runtime, out of the store, on a machine with
    # no toolchain in its profile.
    #
    # Note it is a *session* variable: it reaches Hyprland at login and not
    # before, so the plugin appears after a logout and back in, not on
    # `nixos-rebuild switch` alone.
    environment.sessionVariables.HYPR_PLUGIN_DIR = pkgs.symlinkJoin {
      name = "hyprland-plugins";
      paths = [ pkgs.hyprglass ];
    };

    # hypridle's lock command below is the shell's lock screen, which needs
    # quickshell's config dir linked and its `cosmos-lock` PAM stack declared.
    # Named rather than assumed: a profile happening to enable both is not the
    # same as this module being able to rely on it (S8).
    my.quickshell.enable = lib.mkDefault true;
    my.quickshell.users = lib.mkDefault cfg.users;

    # Needed to authenticate *hyprlock*, which is still installed below as the
    # fallback. This was missing, and its absence was not harmless: with no
    # /etc/pam.d/hyprlock, PAM falls through to /etc/pam.d/other — `pam_deny`
    # for auth on NixOS — so hyprlock took the session and then rejected every
    # correct password. Locking the Hyprland session was a one-way trip to a
    # TTY, which is also why it took moving the lock to notice.
    security.pam.services.hyprlock = { };

    environment.etc."xdg/hypr/hypridle.conf".text =
      let
        hyprctl = "${config.programs.hyprland.package}/bin/hyprctl";

        # files/quickshell/lock, and the same command sway.nix uses: the lock
        # speaks ext-session-lock-v1 rather than being a Hyprland program, so
        # the two compositors no longer need a lock each.
        #
        # `-n` exits immediately when a lock is already up, which is exactly
        # what the `pidof hyprlock ||` guard here used to do by hand. No `-d`:
        # before_sleep_cmd must not return until the screen is actually locked.
        lock = "${pkgs.quickshell}/bin/quickshell -n -c lock";
      in
      ''
        general {
          lock_cmd = ${lock}
          before_sleep_cmd = ${lock}
          after_sleep_cmd = ${hyprctl} dispatch dpms on
        }

        listener {
          timeout = 300
          on-timeout = ${lock}
        }

        listener {
          timeout = 330
          on-timeout = ${hyprctl} dispatch dpms off
          on-resume = ${hyprctl} dispatch dpms on
        }
      '';

    systemd.user.services.hypridle = {
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];

      unitConfig.ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";

      serviceConfig = {
        Type = "simple";
        Restart = "always";
        ExecStart = "${pkgs.hypridle}/bin/hypridle";
      };
    };
  };
  user = { pkgs, ... }: {
    packages = with pkgs; [
      wtype
      grim
      slurp
      hypridle
      # No longer what hypridle locks with — see the system part — but kept as
      # the fallback while the shell's lock earns trust. `hyprlock` from a
      # terminal is the way back if the new one ever fails to come up, and it
      # can authenticate now that its PAM stack exists.
      hyprlock
      hyprpicker
      hyprsunset
      # The glass the decoration block draws with. In packages as well as in
      # HYPR_PLUGIN_DIR above so that `hyprctl hyprglass status` has something
      # to talk to and the .so can be loaded by hand while tuning; the symlink
      # join is what the config actually loads.
      hyprglass
      # OCR for the control centre's Tools page: grim and slurp take the
      # region, tesseract reads it, wl-copy takes the text.
      #
      # English only, and that is not a default — `pkgs.tesseract` with no
      # override pulls `languages.all`, which is every trained model there is
      # (measured the hard way: a plain `nix-shell -p tesseract` was still
      # downloading after two minutes). One language is a few megabytes and is
      # what reading text off this screen needs; add ids here if that changes.
      (tesseract.override { enableLanguages = [ "eng" ]; })
      wf-recorder
      pavucontrol
      wl-clipboard
      brightnessctl
      networkmanagerapplet
    ];
    files.".config/hypr/hyprland.lua" = ../files/hyprland/hyprland.lua;
  };
}
