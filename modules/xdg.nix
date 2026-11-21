{ mkFeature, ... }@args: mkFeature args {
  name = "xdg";
  system = { lib, pkgs, ... }: {
    xdg.portal = {
      enable = true;
      config.common.default = lib.mkDefault "wlr";
      extraPortals = [ pkgs.xdg-desktop-portal-wlr ];
    };
  };
}
