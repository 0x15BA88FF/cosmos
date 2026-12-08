{ mkFeature, ... }@args:
mkFeature args {
  name = "wps-office";
  user = { pkgs, ... }: {
    packages = [ pkgs.wpsoffice ];
  };
}
