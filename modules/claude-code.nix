{ mkFeature, ... }@args: mkFeature args {
  name = "claude-code";
  user = { pkgs, ... }: {
    packages = [ pkgs.claude-code ];
  };
}
