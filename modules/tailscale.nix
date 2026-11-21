{ mkFeature, ... }@args: mkFeature args {
  name = "tailscale";
  system = _: {
    services.tailscale.enable = true;
  };
}
