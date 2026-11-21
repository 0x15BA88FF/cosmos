[
  (final: prev: {
    devctl = prev.callPackage ./devctl { };
    helium = prev.callPackage ./helium { };
    zen-browser = prev.callPackage ./zen-browser { };
    opencode-v2 = prev.callPackage ./opencode-v2 { };
  })
]
