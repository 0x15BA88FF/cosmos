{ mkFeature, ... }@args: mkFeature args {
  name = "flatpak";
  system = _: {
    services.flatpak.enable = true;
  };
}
