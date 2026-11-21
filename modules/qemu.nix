{ mkFeature, ... }@args: mkFeature args {
  name = "qemu";
  user = { pkgs, ... }: {
    packages = [ pkgs.qemu ];
  };
}
