{ mkFeature, ... }@args: mkFeature args {
  name = "steam";
  system = _: {
    programs.steam.enable = true;
  };
}
