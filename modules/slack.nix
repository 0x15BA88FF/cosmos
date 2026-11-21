{ mkFeature, ... }@args: mkFeature args {
  name = "slack";
  user = { pkgs, ... }: {
    packages = [ pkgs.slack ];
  };
}
