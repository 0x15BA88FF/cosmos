{ mkFeature, ... }@args: mkFeature args {
  name = "pi-coding-agent";
  user = { pkgs, ... }: {
    packages = [ pkgs.pi-coding-agent ];
  };
}
