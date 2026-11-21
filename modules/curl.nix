{ mkFeature, ... }@args:
mkFeature args {
  name = "curl";
  user = { pkgs, ... }: {
    packages = [ pkgs.curl ];
  };
}
