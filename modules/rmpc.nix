{ mkFeature, ... }@args: mkFeature args {
  name = "rmpc";
  user = { pkgs, ... }: {
    packages = [ pkgs.rmpc ];
  };
}
