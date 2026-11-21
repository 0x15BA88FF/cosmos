{ mkFeature, ... }@args: mkFeature args {
  name = "kdenlive";
  user = { pkgs, ... }: {
    packages = [ pkgs.kdePackages.kdenlive ];
  };
}
