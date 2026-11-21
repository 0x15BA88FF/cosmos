# User-only feature template.
# Copy to modules/<name>.nix, rename the feature and fill in the user part.
# Raw config belongs in files/<name>/.
{ mkFeature, ... }@args: mkFeature args {
  name = "git";
  user = { pkgs, ... }: {
    packages = [ pkgs.git ];
    files.".config/git/config" = ../files/git/config;
  };
}
