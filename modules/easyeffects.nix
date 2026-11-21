{ mkFeature, ... }@args: mkFeature args {
  name = "easyeffects";
  system = { pkgs, lib, ... }: {
    systemd.user.services.easyeffects = {
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];

      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.easyeffects} --hide-window";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
  user = { pkgs, ... }: {
    packages = [ pkgs.easyeffects ];
  };
}
