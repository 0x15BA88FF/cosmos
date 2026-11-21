{ mkFeature, ... }@args: mkFeature args {
  name = "cursor-cli";
  user = { pkgs, ... }: {
    packages = [ pkgs.cursor-cli ];
  };
}
