# Usage in a module file:
#   { mkFeature, ... }@args: mkFeature args { name = "x"; system = ...; user = ...; }
args@{ config, lib, pkgs ? config._module.args.pkgs, ... }:
{ name, options ? { }, system ? null, user ? null }:
let
  cfg = config.my.${name};
  hasSystem = system != null;
  hasUser = user != null;
  systemActive = hasSystem && (cfg.enable || (hasUser && cfg.users != [ ]));
  userResults = lib.genAttrs (if hasUser then cfg.users else [ ]) (username:
    user (args // {
      inherit cfg pkgs username;
      home = config.users.users.${username}.home;
    }));
in {
  options.my.${name} =
    lib.optionalAttrs hasSystem {
      enable = lib.mkEnableOption "${name} (system part)";
    }
    // lib.optionalAttrs hasUser {
      users = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Accounts that receive the user part of ${name}.";
      };
    }
    // options;

  config = lib.mkMerge [
    (lib.mkIf systemActive (if hasSystem then system (args // { inherit cfg pkgs; }) else { }))
    (lib.mkIf hasUser {
      users.users = lib.mapAttrs (_: r: { packages = r.packages or [ ]; }) userResults;
      my.userFiles = lib.mapAttrs (_: r: r.files or { }) userResults;
    })
  ];
}
