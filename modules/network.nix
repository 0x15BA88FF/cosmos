{ mkFeature, ... }@args: mkFeature args {
  name = "network";
  system = { lib, ... }: {
    networking = {
      firewall.enable = true;
      networkmanager = {
        enable = true;
        wifi.macAddress = lib.mkDefault "random";
        ethernet.macAddress = lib.mkDefault "random";
      };
    };
  };
}
