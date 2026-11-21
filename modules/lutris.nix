{ mkFeature, ... }@args:
mkFeature args {
  name = "lutris";
  user = { pkgs, ... }: {
    packages = with pkgs; [
      lutris
      gamemode
      cabextract
      winetricks
      vulkan-tools
      wineWow64Packages.stable
    ];
  };
}
