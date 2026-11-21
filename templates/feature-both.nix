{ mkFeature, ... }@args:
mkFeature args {
  name = "steam";
  system = _: { programs.steam.enable = true; };
  user = { pkgs, ... }: { packages = [ pkgs.protonup-qt ]; };
}
