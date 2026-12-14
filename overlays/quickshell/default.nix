{ quickshell }:
# Quickshell 0.3.0, which is what the pinned nixpkgs ships, segfaults in its
# NetworkManager backend. Two variants, both use-after-free, both reached from
# a `QObject::destroyed` handler that walks a QHash still holding the pointer
# being destroyed:
#
#   NMDevice::onAvailableSettingsPathsChanged -> ~NMSettings
#     -> NMNetwork::updateReferenceSettings -> QHash<QString, NMSettings*>::values
#   DBusNMWirelessProxy::AccessPointRemoved -> ~NMAccessPoint
#     -> NMWirelessNetwork::updateReferenceAp -> QHash<QString, NMAccessPoint*>::values
#
# So any NM churn -- a profile going away, an access point dropping out of a
# scan -- takes the shell down, and quickshell's own crash handler relaunches
# it straight back into the same burst. files/quickshell/default reads
# `Quickshell.Networking` for the Wi-Fi controls and the connectivity alerts,
# which is what keeps the backend live and the crash reachable.
#
# Upstream fixed the AP variant in 0.3.1 ("Fixed crashes when a wifi network
# disappear") and the settings variant in 0.3.2 ("Fixed networking state
# breaking after restarting NetworkManager"). 0.3.2's buildInputs and
# nativeBuildInputs are identical to 0.3.0's, so this is a tag and a hash and
# nothing else -- no new dependencies, same Qt as the rest of the pin.
#
# Delete this overlay once the nixpkgs pin carries 0.3.2 or newer on its own;
# `quickshell.version` in the pin is the thing to check.
quickshell.overrideAttrs (old: {
  version = "0.3.2";

  src = old.src.override {
    tag = "v0.3.2";
    hash = "sha256-lPbqsyAD5ZoGFMZ1eqAlTULfeP5Nwhy+XvOowF7BE+E=";
  };
})
