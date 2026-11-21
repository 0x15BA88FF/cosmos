{ mkFeature, ... }@args: mkFeature args {
  name = "neru";
  system = { pkgs, lib, ... }: {
    systemd.user.services.neru = {
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];

      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.neru} launch";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
  user = { pkgs, ... }: {
    packages = [ pkgs.neru ];
  };
}
