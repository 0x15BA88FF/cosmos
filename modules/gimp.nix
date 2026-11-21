{ mkFeature, ... }@args: mkFeature args {
  name = "gimp";
  user = { pkgs, ... }: {
    packages = [ pkgs.gimp ];
  };
}
