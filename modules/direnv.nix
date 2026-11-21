{ mkFeature, ... }@args: mkFeature args {
  name = "direnv";
  user = { pkgs, ... }: {
    packages = [ pkgs.direnv ];
    files.".config/direnv/config.toml" = ../files/direnv/config.toml;
  };
}
