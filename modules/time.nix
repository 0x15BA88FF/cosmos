{ mkFeature, ... }@args:
mkFeature args {
  name = "time";
  system = _: {
    services.automatic-timezoned.enable = true;
  };
}
