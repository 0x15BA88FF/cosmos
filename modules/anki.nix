{ mkFeature, ... }@args: mkFeature args {
  name = "anki";
  user = { pkgs, ... }: {
    packages = [ pkgs.anki ];
  };
}
