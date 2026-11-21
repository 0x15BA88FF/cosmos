{ mkFeature, ... }@args:
mkFeature args {
  name = "mpv";
  user =
    { pkgs, ... }:
    let
      mpvOscModern = pkgs.fetchzip {
        url = "https://github.com/maoiscat/mpv-osc-modern/archive/refs/tags/v1.1.1.tar.gz";
        sha256 = "sha256-RMUy8UpSRSCEPAbnGLpJ2NjDsDdkjq8cNsdGwsQ5ANU=";
      };
    in
    {
      packages = [ pkgs.mpv ];
      files = {
        ".config/mpv/scripts/modern.lua" = "${mpvOscModern}/modern.lua";
        ".config/mpv/scripts/mpris.so" = "${pkgs.mpvScripts.mpris}/share/mpv/scripts/mpris.so";
        ".config/mpv/fonts/Material-Design-Iconic-Font.ttf" =
          "${mpvOscModern}/Material-Design-Iconic-Font.ttf";
      };
    };
}
