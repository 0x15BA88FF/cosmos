{ mkFeature, ... }@args:
mkFeature args {
  name = "latex";
  user = { pkgs, ... }: {
    packages = with pkgs; [
      (texliveMedium.withPackages (
        ps: with ps; [
          latexmk
          chktex
        ]
      ))
      texlab
      tex-fmt
    ];
  };
}
