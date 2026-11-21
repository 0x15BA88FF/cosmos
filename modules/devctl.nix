{ mkFeature, ... }@args: mkFeature args {
  name = "devctl";
  user = { pkgs, ... }: {
    packages = [ pkgs.devctl ];
  };
}
