{ mkFeature, ... }@args: mkFeature args {
  name = "codex";
  user = { pkgs, ... }: {
    packages = [ pkgs.codex ];
  };
}
