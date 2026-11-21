{ mkFeature, ... }@args: mkFeature args {
  name = "blender";
  user = { pkgs, ... }: {
    packages = [ pkgs.blender ];
  };
}
