{ mkFeature, ... }@args: mkFeature args {
  name = "audacity";
  user = { pkgs, ... }: {
    packages = [ pkgs.audacity ];
  };
}
