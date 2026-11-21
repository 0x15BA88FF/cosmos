# AGENTS

Read `RULES.md` first; it is the source of truth for placement, structure, and refactor rules.

## Repo shape

- Flake-based NixOS config, no Home Manager. `flake.nix` auto-discovers hosts from `hosts/*/` (dirs not starting `_`) and builds `nixosConfigurations.<host>`.
- `modules/` is flat and auto-imported by `modules/default.nix`; every feature module except `core.nix`/`default.nix`/`_*` must call `mkFeature` from `lib/mk-feature.nix`. Never edit import lists to register a module.
- `profiles/` are flat bundles: only imports, `my.<feature>.enable`, and `my.<feature>.users = lib.mkDefault config.my.accounts`.
- `users/<name>.nix` defines the account and appends `my.accounts = [ "<name>" ]`.
- `hosts/<host>/default.nix` holds imports, `system.stateVersion`, and per-host enables/overrides; keep it <= 30 non-blank, non-comment lines (audit-enforced). `hardware.nix` holds generated hardware, bootloader, kernel/GPU/disk specifics. Hostname comes from the directory name.
- `files/<feature>/` holds raw config mirrored to `$HOME` targets; link it via `user = ...: { files."<rel-path>" = ../files/<feature>/...; }`. Targets are relative to `$HOME`, no leading `/` or `..`. Files are read-only store symlinks managed by `core.nix` tmpfiles.
- `templates/` has copyable `feature-user/system/both.nix` starters; not imported.

## Module pattern

```nix
{ mkFeature, ... }@args: mkFeature args {
  name = "feature-name"; # kebab-case, matches file name and my.<name>
  system = { cfg, pkgs, ... }: { /* P2-only system config */ };
  user = { cfg, pkgs, username, home, ... }: {
    packages = [ pkgs.foo ];
    files.".config/foo/config" = ../files/feature-name/config;
  };
}
```

- `system` activates when `enable = true` or any user is assigned. `user` packages/files apply per account in `my.<name>.users`.
- Put only P2-required bits in `system`; packages/config go in `user` (P1/P4). One feature per file (S1).

## Verification

- Build every host before committing:
  ```sh
  for h in hosts/*/; do
    nix build ".#nixosConfigurations.$(basename "$h").config.system.build.toplevel" --no-link
  done
  ```
- Run rule checks: `scripts/audit.sh`
- Never run `nixos-rebuild switch`, `boot`, or `test`.

## Change discipline

- Classify the change with P-rules in `RULES.md`.
- Edit the one module that owns the feature, or the host/profile for placement.
- One logical change per commit; do not mix refactors with behavior changes.
- Before creating a module, search for an existing one that nearly fits (L5). Extract on second use (L1).
- When unsure, prefer user-level placement (P5).