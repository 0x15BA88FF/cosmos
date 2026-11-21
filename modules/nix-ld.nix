{ mkFeature, ... }@args:
mkFeature args {
  name = "nix-ld";
  system = _: {
    programs.nix-ld.enable = true;
  };
}
