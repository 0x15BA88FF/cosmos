[
  (final: prev: {
    devctl = prev.callPackage ./devctl { };
    helium = prev.callPackage ./helium { };
    opencode-v2 = prev.callPackage ./opencode-v2 { };
    # A version bump of a package nixpkgs already has, not a new derivation, so
    # it takes the old one as an argument rather than going through
    # `callPackage`: `callPackage` resolves arguments against the final package
    # set, which would hand this its own output and recurse forever.
    quickshell = import ./quickshell { inherit (prev) quickshell; };
  })
]
