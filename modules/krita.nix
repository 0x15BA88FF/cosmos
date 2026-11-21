{ mkFeature, ... }@args: mkFeature args {
  name = "krita";
  user = { pkgs, ... }: {
    packages = [ pkgs.krita ];
  };
}
