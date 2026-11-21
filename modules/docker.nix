{ mkFeature, ... }@args: mkFeature args {
  name = "docker";
  system = _: {
    virtualisation.docker.enable = true;
  };
}
