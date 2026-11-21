{
  pkgs,
  lib,
  config,
  ...
}:
{
  users.users.null = {
    shell = pkgs.zsh;
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "input"
    ]
    ++ lib.optional config.hardware.uinput.enable "uinput"
    ++ lib.optional config.virtualisation.docker.enable "docker"
    ++ lib.optional config.networking.networkmanager.enable "networkmanager";
  };

  my.accounts = [ "null" ];
}
