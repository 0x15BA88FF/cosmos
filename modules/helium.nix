{ mkFeature, ... }@args: mkFeature args {
  name = "helium";
  user = { pkgs, ... }: {
    packages = [ pkgs.helium ];
  };
}
