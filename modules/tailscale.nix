{ mkFeature, ... }@args:
mkFeature args {
  name = "tailscale";
  system =
    { config, lib, ... }:
    let
      # The desktop user tailscaled takes `up` and `down` from.
      #
      # `tailscale status` is readable by anyone, but changing the connection is
      # not: tailscaled checks the caller against the operator in its prefs and
      # refuses everyone else. The island's Tailscale toggle is an unprivileged
      # call, so without this it could only ever report the state, never change
      # it — TailscaleService surfaces that refusal as `denied` and draws the
      # action dim rather than offering a button that cannot work.
      #
      # tailscale records exactly one operator, so on a host with several
      # accounts this is the first of them; the rest keep the read-only status
      # the island's display needs anyway. The alternative — a polkit rule over
      # tailscaled.service, the way kanata does it — would stop the daemon
      # rather than disconnect, which is a heavier thing than the toggle means.
      operator = lib.head config.my.accounts;
    in
    {
      services.tailscale = {
        enable = true;

        extraSetFlags = lib.optionals (config.my.accounts != [ ]) [
          "--operator=${operator}"
        ];
      };
    };
}
