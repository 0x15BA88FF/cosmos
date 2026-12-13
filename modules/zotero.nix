{ mkFeature, ... }@args:
mkFeature args {
  name = "zotero";
  user =
    { pkgs, ... }:
    {
      # Zotero keeps its Mozilla profile in ~/.zotero and has no environment
      # variable for it, only `--profile`. So the package is wrapped to pass
      # one. The desktop entry runs bare `zotero` and resolves it on PATH, so
      # it finds this wrapper too rather than going around it.
      #
      # The library itself is not this path -- that is ~/Zotero, recorded in
      # the profile's own prefs, and moving the profile carries it along.
      packages = [
        (pkgs.symlinkJoin {
          name = "zotero-xdg-profile-${pkgs.zotero.version}";
          paths = [ pkgs.zotero ];
          nativeBuildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            rm "$out/bin/zotero"
            makeWrapper "${pkgs.zotero}/bin/zotero" "$out/bin/zotero" \
              --add-flags '--profile "$HOME/.local/share/zotero/profile"'
          '';
        })
      ];
    };
}
