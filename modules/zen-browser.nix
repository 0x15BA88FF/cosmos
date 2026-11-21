{ mkFeature, ... }@args: mkFeature args {
  name = "zen-browser";
  user = { pkgs, ... }: {
    packages = [ pkgs.zen-browser ];
  };
}
