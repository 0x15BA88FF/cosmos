{ lib, config, ... }:
{
  my.power.enable = true;
  my.splash.enable = true;
  my.audio.enable = true;
  my.bluetooth.enable = true;
  my.xdg.enable = true;
  my.ly.enable = true;
  my.localsend.enable = true;
  my.flatpak.enable = true;
  my.obs-studio.enable = true;

  my.cursor-theme.users = lib.mkDefault config.my.accounts;
  my.icon-theme.users = lib.mkDefault config.my.accounts;
  my.sway.users = lib.mkDefault config.my.accounts;
  my.hyprland.users = lib.mkDefault config.my.accounts;
  my.quickshell.users = lib.mkDefault config.my.accounts;
  my.clipcat.users = lib.mkDefault config.my.accounts;
  my.flameshot.users = lib.mkDefault config.my.accounts;
  my.easyeffects.users = lib.mkDefault config.my.accounts;
  my.nvim.users = lib.mkDefault config.my.accounts;
  my.yazi.users = lib.mkDefault config.my.accounts;
  my.ghostty.users = lib.mkDefault config.my.accounts;
  my.nautilus.users = lib.mkDefault config.my.accounts;
  my.mpv.users = lib.mkDefault config.my.accounts;
  my.zathura.users = lib.mkDefault config.my.accounts;
  my.imv.users = lib.mkDefault config.my.accounts;
  my.mousepad.users = lib.mkDefault config.my.accounts;
  my.opencode.users = lib.mkDefault config.my.accounts;
  my.claude-code.users = lib.mkDefault config.my.accounts;
  my.herdr.users = lib.mkDefault config.my.accounts;
  my.latex.users = lib.mkDefault config.my.accounts;

  my.anki.users = lib.mkDefault config.my.accounts;
  my.blender.users = lib.mkDefault config.my.accounts;
  my.darktable.users = lib.mkDefault config.my.accounts;
  my.discord.users = lib.mkDefault config.my.accounts;
  my.godot.users = lib.mkDefault config.my.accounts;
  my.helium.users = lib.mkDefault config.my.accounts;
  my.kdenlive.users = lib.mkDefault config.my.accounts;
  my.krita.users = lib.mkDefault config.my.accounts;
  my.obsidian.users = lib.mkDefault config.my.accounts;
  my.prism-launcher.users = lib.mkDefault config.my.accounts;
  my.slack.users = lib.mkDefault config.my.accounts;
  my.zotero.users = lib.mkDefault config.my.accounts;
  my.wps-office.users = lib.mkDefault config.my.accounts;
}
