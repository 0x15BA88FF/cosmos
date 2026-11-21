{ mkFeature, ... }@args:
mkFeature args {
  name = "lunar-client";
  user = { pkgs, ... }: {
    packages = [ pkgs.lunar-client ];
  };
}
