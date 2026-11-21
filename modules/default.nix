# Auto-import every flat module. _-prefixed files are ignored.
{ lib, ... }: {
  imports = lib.pipe (builtins.readDir ./.) [
    (lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n
      && n != "default.nix" && !(lib.hasPrefix "_" n)))
    (lib.mapAttrsToList (n: _: ./. + "/${n}"))
  ];
}
