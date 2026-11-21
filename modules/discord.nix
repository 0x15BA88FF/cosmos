{ mkFeature, ... }@args: mkFeature args {
  name = "discord";
  user = { pkgs, ... }: {
    packages = [ pkgs.vesktop ];
  };
}
