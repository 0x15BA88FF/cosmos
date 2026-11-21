{ mkFeature, ... }@args: mkFeature args {
  name = "nix-settings";
  system = { lib, ... }: {
    nix = {
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 7d";
      };
      optimise = {
        automatic = true;
        dates = [ "weekly" ];
      };
      settings = {
        auto-optimise-store = true;
        experimental-features = [
          "flakes"
          "nix-command"
        ];
      };
    };

    system.autoUpgrade.enable = lib.mkDefault true;
  };
}
