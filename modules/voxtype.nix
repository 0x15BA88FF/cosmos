{ mkFeature, ... }@args: mkFeature args {
  name = "voxtype";
  user = { pkgs, ... }: {
    packages = [ pkgs.voxtype ];
  };
}
