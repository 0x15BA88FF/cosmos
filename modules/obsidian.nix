{ mkFeature, ... }@args:
mkFeature args {
  name = "obsidian";
  user = { pkgs, ... }: {
    packages = [ pkgs.obsidian ];
  };
}
