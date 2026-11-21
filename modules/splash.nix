{ mkFeature, ... }@args: mkFeature args {
  name = "splash";
  system = { pkgs, lib, ... }: {
    boot = {
      consoleLogLevel = 3;
      initrd.verbose = false;
      kernelParams = [
        "quiet"
        "udev.log_level=3"
        "systemd.show_status=auto"
      ];
      plymouth = {
        enable = true;
        theme = lib.mkForce "spinner_alt";
        themePackages = with pkgs; [
          (adi1090x-plymouth-themes.override {
            selected_themes = [ "spinner_alt" ];
          })
        ];
      };
    };
  };
}
