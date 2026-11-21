{ config, ... }:
{
  imports = [
    ./hardware.nix
    ../../profiles/base.nix
    ../../profiles/laptop.nix
    ../../users/null.nix
  ];

  system.stateVersion = "25.05";

  my.docker.enable = true;
  my.tailscale.enable = true;
  my.ssh-server.enable = true;

  my.kanata.users = config.my.accounts;
  my.steam.enable = true;
}
