{ mkFeature, ... }@args: mkFeature args {
  name = "mousepad";
  user = { pkgs, ... }: {
    packages = [ pkgs.mousepad ];
  };
}
