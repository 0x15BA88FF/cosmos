# System-only feature template.
# Copy to modules/<name>.nix, rename the feature and fill in the system part.
{ mkFeature, ... }@args: mkFeature args {
  name = "ssh-server";
  system = _: { services.openssh.enable = true; };
}
