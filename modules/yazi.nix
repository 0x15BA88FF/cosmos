{ mkFeature, ... }@args:
mkFeature args {
  name = "yazi";
  system = _: {
    programs.yazi.enable = true;
  };
  user = { pkgs, ... }: {
    files = {
      ".config/yazi/yazi.toml" = ../files/yazi/yazi.toml;
      ".config/yazi/keymap.toml" = ../files/yazi/keymap.toml;
      ".config/yazi/plugins/mount.yazi" = "${pkgs.yaziPlugins.mount}";
      ".config/yazi/plugins/recycle-bin.yazi" = "${pkgs.yaziPlugins.recycle-bin}";
    };
  };
}
