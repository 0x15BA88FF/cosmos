{ mkFeature, ... }@args:
mkFeature args {
  name = "sway";
  system = { cfg, pkgs, lib, ... }: {
    programs.sway = {
      enable = true;
      extraPackages = [ ];
      wrapperFeatures.gtk = true;
    };

    # swayidle's lock command below is the shell's lock screen, which needs
    # quickshell's config dir linked and its `cosmos-lock` PAM stack declared
    # (S8, same as modules/hyprland.nix).
    my.quickshell.enable = lib.mkDefault true;
    my.quickshell.users = lib.mkDefault cfg.users;

    # Kept for swaylock, which is still installed below as the fallback
    security.pam.services.swaylock = { };

    systemd.user.services.swayidle =
      let
        # files/quickshell/lock, the same lock modules/hyprland.nix now points
        # hypridle at: one ext-session-lock-v1 client for both compositors
        # instead of a swaylock here and a hyprlock there.
        #
        # `-n` is the already-locked guard. `-d` keeps the parity
        # `swaylock --daemonize` had here — swayidle runs these in its own
        # event loop and a timeout action that blocks stops it idling.
        lock = "${pkgs.quickshell}/bin/quickshell -n -d -c lock";
        display = status: ''${pkgs.sway}/bin/swaymsg "output * power ${status}"'';
      in
      {
        after = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];

        unitConfig.ConditionEnvironment = "SWAYSOCK";

        serviceConfig = {
          Type = "simple";
          Restart = "always";
          ExecStart =
            with lib;
            concatStringsSep " " [
              "${pkgs.swayidle}/bin/swayidle -w"
              "timeout 300 '${lock}'"
              "timeout 330 '${display "off"}'"
              "resume '${display "on"}'"
              "after-resume '${display "on"}'"
              "before-sleep '${display "off"}; ${lock}'"
              "lock '${display "off"}; ${lock}'"
              "unlock '${display "on"}'"
            ];
        };
      };
  };
  user = { pkgs, ... }: {
    packages = with pkgs; [
      wtype
      swayidle
      # No longer what swayidle locks with — see the system part — but kept as
      # the way back if the shell's lock ever fails to come up
      swaylock
      pavucontrol
      wl-clipboard
      brightnessctl
      networkmanagerapplet
    ];
    files.".config/sway/config" = ../files/sway/config;
  };
}
