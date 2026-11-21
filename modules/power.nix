{ mkFeature, ... }@args:
mkFeature args {
  name = "power";
  system = _: {
    zramSwap.enable = true;
    services.upower.enable = true;
    services.power-profiles-daemon.enable = true;
  };
}
