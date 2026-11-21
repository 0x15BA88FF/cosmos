{ mkFeature, ... }@args:
mkFeature args {
  name = "imv";
  user = { pkgs, ... }: {
    packages = [ pkgs.imv ];
  };
}
