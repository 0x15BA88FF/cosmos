{ mkFeature, ... }@args: mkFeature args {
  name = "github-cli";
  user = { pkgs, ... }: {
    packages = [ pkgs.gh ];
  };
}
