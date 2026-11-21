{ mkFeature, ... }@args: mkFeature args {
  name = "antigravity-cli";
  user = { pkgs, ... }: {
    packages = [ pkgs.antigravity-cli ];
  };
}
