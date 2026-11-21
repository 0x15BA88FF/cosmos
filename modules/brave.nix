{ mkFeature, ... }@args: mkFeature args {
  name = "brave";
  user = { pkgs, ... }: {
    packages = [ pkgs.brave ];
  };
}
