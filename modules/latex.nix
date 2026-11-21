{ mkFeature, ... }@args:
mkFeature args {
  name = "latex";
  user = { pkgs, ... }: {
    packages = with pkgs; [
      (texlive.combine {
        inherit (texlive) scheme-medium;
        inherit (texlive.pkgs) latexmk chktex;
      })
      texlab
      tex-fmt
    ];
  };
}
