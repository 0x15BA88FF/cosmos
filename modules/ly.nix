{ mkFeature, ... }@args:
mkFeature args {
  name = "ly";
  system = _: {
    services.displayManager.ly = {
      enable = true;
      settings = {
        animation = "matrix";
        # ly's compiled-in default writes this straight into $HOME. Its own
        # config.ini ships `.local/state/ly-session.log` instead, but NixOS
        # generates a minimal config from `settings`, so that file is never
        # read and the built-in default is what applies. Name it here.
        session_log = ".local/state/ly-session.log";
      };
    };
  };
}
