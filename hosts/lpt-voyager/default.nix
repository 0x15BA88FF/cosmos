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
  my.rex.enable = true;
  my.rex.users = config.my.accounts;

  my.kanata.users = config.my.accounts;
  my.steam.enable = true;

  # Link configs from this checkout so Quickshell/Hyprland auto-reload edits
  my.liveFilesRoot = "/home/null/Dev/hosts/github.com/0x15ba88ff/cosmos";
}
