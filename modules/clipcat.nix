{ mkFeature, ... }@args:
mkFeature args {
  name = "clipcat";
  system = { pkgs, lib, ... }: {
    systemd.user.services.clipcat = {
      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];

      serviceConfig = {
        Type = "simple";
        Restart = "on-failure";
        ExecStartPre = "${lib.getExe' pkgs.coreutils "rm"} -f %t/clipcat/grpc.sock";
        ExecStart = "${lib.getExe' pkgs.clipcat "clipcatd"} --no-daemon --replace";
      };
    };
  };
  user = { pkgs, ... }: {
    packages = [ pkgs.clipcat ];
    files.".config/clipcat/clipcatd.toml" = ../files/clipcat/clipcatd.toml;
  };
}
