{ mkFeature, ... }@args:
mkFeature args {
  name = "vim";
  user = { pkgs, ... }: {
    packages = [ pkgs.vim ];
  };
}
