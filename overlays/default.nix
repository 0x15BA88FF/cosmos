[
  (final: prev: {
    devctl = prev.callPackage ./devctl { };
    helium = prev.callPackage ./helium { };
    opencode-v2 = prev.callPackage ./opencode-v2 { };
  })
]
