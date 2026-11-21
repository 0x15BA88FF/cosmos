{ config, lib, ... }:
let
  parentsOf =
    rel:
    let
      parts = lib.init (lib.splitString "/" rel);
    in
    lib.genList (i: lib.concatStringsSep "/" (lib.take (i + 1) parts)) (lib.length parts);

  rulesFor =
    user: files:
    let
      u = config.users.users.${user};
    in
    (lib.concatMap (rel: map (d: "d ${u.home}/${d} - ${user} ${u.group} - -") (parentsOf rel)) (
      lib.attrNames files
    ))
    ++ lib.mapAttrsToList (rel: src: "L+ ${u.home}/${rel} - - - - ${src}") files;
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
  };

  config.systemd.tmpfiles.rules = lib.unique (
    lib.concatLists (lib.mapAttrsToList rulesFor config.my.userFiles)
  );
}
