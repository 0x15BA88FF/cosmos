{ mkFeature, ... }@args:
mkFeature args {
  name = "quickshell";
  system = { lib, ... }: {
    services.udisks2.enable = lib.mkDefault true;
  };
  user = { pkgs, ... }: {
    packages = with pkgs; [
      cava
      udisks2
      qt6.qtsvg
      quickshell
      qt6.qt5compat
      qt6.qtwayland
      qt6.qtmultimedia
      qt6.qtimageformats
      adwaita-icon-theme
    ];
    files = {
      ".config/quickshell/default" = ../files/quickshell/default;
      "Pictures/Wallpapers" = ../files/quickshell/wallpapers;
    };
  };
}
