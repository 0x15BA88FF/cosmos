{ mkFeature, ... }@args:
mkFeature args {
  name = "hyprland";
  system = { pkgs, config, ... }: {
    programs.hyprland.enable = true;

    environment.etc."xdg/hypr/hypridle.conf".text =
      let
        hyprctl = "${config.programs.hyprland.package}/bin/hyprctl";
        hyprlock = "${pkgs.hyprlock}/bin/hyprlock";
        lock = "pidof hyprlock || ${hyprlock}";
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
      hyprlock
      hyprpicker
      hyprsunset
      # OCR for the control centre's Tools page: grim and slurp take the
      # region, tesseract reads it, wl-copy takes the text. The language data
      # is a separate derivation and tesseract is useless without it.
      tesseract
      wf-recorder
      pavucontrol
      wl-clipboard
      brightnessctl
      networkmanagerapplet
    ];
    files.".config/hypr/hyprland.lua" = ../files/hyprland/hyprland.lua;
  };
}
