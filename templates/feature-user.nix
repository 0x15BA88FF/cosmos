{ mkFeature, ... }@args:
mkFeature args {
  name = "git";
  user = { pkgs, ... }: {
    packages = [ pkgs.git ];
    files.".config/git/config" = ../files/git/config;
  };
}
