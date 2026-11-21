{ mkFeature, ... }@args:
mkFeature args {
  name = "audio";
  system = _: {
    security.rtkit.enable = true;

    services.pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
    };
  };
}
