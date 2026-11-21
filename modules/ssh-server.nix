{ mkFeature, ... }@args: mkFeature args {
  name = "ssh-server";
  system = _: {
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = "no";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };
  };
}
