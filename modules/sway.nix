{ mkFeature, ... }@args: mkFeature args {
  name = "sway";
  system = { pkgs, lib, ... }: {
    programs.sway = {
      enable = true;
      extraPackages = [ ];
      wrapperFeatures.gtk = true;
    };

    security.pam.services.swaylock = { };

    systemd.user.services.swayidle =
      let
        lock = "${pkgs.swaylock}/bin/swaylock --daemonize";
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
      swaylock
      pavucontrol
      wl-clipboard
      brightnessctl
      networkmanagerapplet
    ];
    files.".config/sway/config" = ../files/sway/config;
  };
}
