{ mkFeature, ... }@args:
mkFeature args {
  name = "rex";
  system = _: {
    services.rex.enable = true;
  };
  user = _: { };
}
