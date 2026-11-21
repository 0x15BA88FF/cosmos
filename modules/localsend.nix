{ mkFeature, ... }@args:
mkFeature args {
  name = "localsend";
  system = _: {
    programs.localsend.enable = true;
  };
}
