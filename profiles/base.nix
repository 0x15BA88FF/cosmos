{ lib, config, ... }:
{
  my.nix-settings.enable = true;
  my.time.enable = true;
  my.session-env.enable = true;
  my.nix-ld.enable = true;
  my.network.enable = true;
  my.fonts.enable = true;
  my.ssh.enable = true;
  my.starship.enable = true;

  my.git.users = lib.mkDefault config.my.accounts;
  my.curl.users = lib.mkDefault config.my.accounts;
  my.vim.users = lib.mkDefault config.my.accounts;
  my.btop.users = lib.mkDefault config.my.accounts;
  my.direnv.users = lib.mkDefault config.my.accounts;
  my.atuin.users = lib.mkDefault config.my.accounts;
  my.zsh.users = lib.mkDefault config.my.accounts;
  my.tmux.users = lib.mkDefault config.my.accounts;
  my.devctl.users = lib.mkDefault config.my.accounts;
  my.github-cli.users = lib.mkDefault config.my.accounts;
}
