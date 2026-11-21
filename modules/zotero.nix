{ mkFeature, ... }@args:
mkFeature args {
  name = "zotero";
  user = { pkgs, ... }: {
    packages = [ pkgs.zotero ];
  };
}
