{ mkFeature, ... }@args: mkFeature args {
  name = "prism-launcher";
  user = { pkgs, ... }: {
    packages = [ pkgs.prismlauncher ];
  };
}
