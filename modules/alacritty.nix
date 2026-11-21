{ mkFeature, ... }@args: mkFeature args {
  name = "alacritty";
  user = { pkgs, ... }: {
    packages = [ pkgs.alacritty ];
  };
}
