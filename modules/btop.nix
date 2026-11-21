{ mkFeature, ... }@args: mkFeature args {
  name = "btop";
  user = { pkgs, ... }: {
    packages = [ pkgs.btop ];
    files.".config/btop/btop.conf" = ../files/btop/btop.conf;
  };
}
