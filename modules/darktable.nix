{ mkFeature, ... }@args: mkFeature args {
  name = "darktable";
  user = { pkgs, ... }: {
    packages = [ pkgs.darktable ];
  };
}
