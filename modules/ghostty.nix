{ mkFeature, ... }@args: mkFeature args {
  name = "ghostty";
  user = { pkgs, ... }: {
    packages = [ pkgs.ghostty ];
    files.".config/ghostty/config" = ../files/ghostty/config;
  };
}
