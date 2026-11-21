{ mkFeature, ... }@args:
mkFeature args {
  name = "opencode";
  user = { pkgs, ... }: {
    packages = [ pkgs.opencode-v2 ];
  };
}
