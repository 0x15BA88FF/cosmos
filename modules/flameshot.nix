{ mkFeature, ... }@args: mkFeature args {
  name = "flameshot";
  system = { pkgs, lib, ... }: {
    systemd.user.services.flameshot = {
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];

      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.flameshot}";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
  user = { pkgs, ... }: {
    packages = [ pkgs.flameshot ];
    files.".config/flameshot/flameshot.ini" = ../files/flameshot/flameshot.ini;
  };
}
