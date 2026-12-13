{ mkFeature, ... }@args:
mkFeature args {
  name = "herdr";
  # Not in nixpkgs. Upstream ships and maintains its own flake, which the
  # install docs point at, so the pinned input in flake.nix is the package
  # rather than another overlays/ derivation to keep current by hand.
  user =
    { inputs, pkgs, ... }:
    {
      packages = [ inputs.herdr.packages.${pkgs.system}.default ];
    };
}
