{ mkFeature, ... }@args:
mkFeature args {
  name = "nautilus";
  user = { pkgs, ... }: {
    packages = [ pkgs.nautilus ];
  };
}
