{ mkFeature, ... }@args:
mkFeature args {
  name = "godot";
  user = { pkgs, ... }: {
    packages = [ pkgs.godot ];
  };
}
