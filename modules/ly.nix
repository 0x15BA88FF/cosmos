{ mkFeature, ... }@args: mkFeature args {
  name = "ly";
  system = _: {
    services.displayManager.ly = {
      enable = true;
      settings.animation = "matrix";
    };
  };
}
