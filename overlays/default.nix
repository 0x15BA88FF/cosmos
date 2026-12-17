[
  (final: prev: {
    devctl = prev.callPackage ./devctl { };
    helium = prev.callPackage ./helium { };
    # A Hyprland plugin, so it is built by `hyprlandPlugins.mkHyprlandPlugin`
    # rather than plain `mkDerivation` -- that is what puts Hyprland's own
    # headers and buildInputs in scope, which a plugin compiles against. The
    # builder is not a top-level attribute, so it is named here; everything
    # else the derivation asks for `callPackage` finds on its own.
    hyprglass = prev.callPackage ./hyprglass {
      inherit (final.hyprlandPlugins) mkHyprlandPlugin;
    };
    opencode-v2 = prev.callPackage ./opencode-v2 { };
    # A version bump of a package nixpkgs already has, not a new derivation, so
    # it takes the old one as an argument rather than going through
    # `callPackage`: `callPackage` resolves arguments against the final package
    # set, which would hand this its own output and recurse forever.
    quickshell = import ./quickshell { inherit (prev) quickshell; };
  })
]
