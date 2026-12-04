{ config, lib, ... }:
let
  parentsOf =
    rel:
    let
      parts = lib.init (lib.splitString "/" rel);
    in
    lib.genList (i: lib.concatStringsSep "/" (lib.take (i + 1) parts)) (lib.length parts);

  # Repo sources are store paths during a flake evaluation. Live mode swaps
  # that store prefix for the mutable checkout so apps can watch and reload
  # the files themselves. Sources outside the repo (package files) stay as-is.
  repoRoot = toString ../.;
  liveSource =
    src:
    let
      path = toString src;
      prefix = repoRoot + "/";
    in
    if config.my.liveFilesRoot != null && lib.hasPrefix prefix path then
      "${config.my.liveFilesRoot}/${lib.removePrefix prefix path}"
    else
      path;

  rulesFor =
    user: files:
    let
      u = config.users.users.${user};
      dirs = lib.concatMap parentsOf (lib.attrNames files);
    in
    map (d: "r ${u.home}/${d} - - - - -") dirs
    ++ map (d: "d ${u.home}/${d} - ${user} ${u.group} - -") dirs
    ++ lib.mapAttrsToList (rel: src: "L+ ${u.home}/${rel} - - - - ${liveSource src}") files;
in
{
  options.my = {
    accounts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Login accounts on this host. Appended to by users/<name>.nix.";
    };
    userFiles = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.path);
      default = { };
      internal = true;
      description = "user -> (path relative to $HOME -> source). Written by mkFeature, rendered here.";
    };
    liveFilesRoot = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Absolute path to a mutable checkout. When set, linked config files
        point into that checkout instead of the read-only Nix store, so apps
        with config auto-reload (Quickshell, Hyprland) pick up edits without
        a rebuild. Development-only: the live system then depends on the
        checkout staying in place.
      '';
    };
  };

  config.systemd.tmpfiles.rules = lib.unique (
    lib.concatLists (lib.mapAttrsToList rulesFor config.my.userFiles)
  );
}
