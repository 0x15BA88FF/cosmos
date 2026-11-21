{ mkFeature, ... }@args:
mkFeature args {
  name = "zathura";
  user = { pkgs, ... }: {
    packages = [ pkgs.zathura ];
    files.".config/zathura/zathurarc" = ../files/zathura/zathurarc;
  };
}
