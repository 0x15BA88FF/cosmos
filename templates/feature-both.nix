# Both-parts feature template.
# Copy to modules/<name>.nix, rename the feature and fill in both parts.
# Listing any account in my.<name>.users also activates the system part.
{ mkFeature, ... }@args: mkFeature args {
  name = "steam";
  system = _: { programs.steam.enable = true; };
  user = { pkgs, ... }: { packages = [ pkgs.protonup-qt ]; };
}
