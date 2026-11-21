{ mkFeature, ... }@args: mkFeature args {
  name = "atuin";
  system = { lib, ... }: {
    programs.atuin.enable = true;
    environment.variables.ATUIN_CONFIG_DIR = lib.mkForce null;
  };
  user = _: {
    files.".config/atuin/config.toml" = ../files/atuin/config.toml;
  };
}
