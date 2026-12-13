# NixOS config

Flat, rule-driven, multi-host and multi-user NixOS configuration. No Home Manager.
Read `RULES.md` before changing anything.

## Layout

- `modules/` — flat, auto-imported features. `core.nix` is infrastructure; everything else is a feature.
- `profiles/` — flat device-class/role bundles of feature enables and users lists.
- `users/` — flat account definitions. Each registers itself in `my.accounts`.
- `hosts/<hostname>/` — `default.nix` plus `hardware.nix`; hostname equals the directory name.
- `files/<feature>/` — raw config linked into `$HOME` (data; may nest).
- `scripts/audit.sh` — rule checks.

## Documentation

- [`RULES.md`](RULES.md) — placement, structure and refactor rules. The source of truth; read it
  before changing anything.
- [`AGENTS.md`](AGENTS.md) — repo shape, the `mkFeature` pattern, and how to verify a change.
- [`files/quickshell/DYNAMIC_ISLAND.md`](files/quickshell/DYNAMIC_ISLAND.md) — the Dynamic Island
  shell: how it is built, the invariants it rests on, and what the `DI-NNN` citations in its QML
  stand for. It sits beside the code it describes, and is not linked into `$HOME` — under
  `files/quickshell/` only `default/`, `lock/` and `wallpapers/` are.

## Add a feature

1. Create `modules/<name>.nix` with a `mkFeature` module (see the module pattern in `AGENTS.md`).
2. Set `name = "<name>";` and put packages/files in `user`, system options in `system`.
3. Put raw config under `files/<name>/` and link it from `files`.
4. Enable it from a profile (`my.<name>.enable = true;` or `my.<name>.users = lib.mkDefault config.my.accounts;`) or from a host.
5. Run the build and `scripts/audit.sh`.

## Add a host

1. `mkdir hosts/<hostname>`.
2. Add `hosts/<hostname>/default.nix` with imports (hardware, profiles, users), `system.stateVersion`, and per-host enables.
3. Add `hosts/<hostname>/hardware.nix` with the generated hardware config, bootloader, kernel modules, GPU/driver selection and disk specifics.
4. The hostname is the directory name; do not set `networking.hostName`.
5. Build `nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel --no-link`.

## Add a user

1. Create `users/<name>.nix` with the account definition and `my.accounts = [ "<name>" ];`.
2. Import it from the host.
3. Profiles give every account their `my.<feature>.users` default (D10).

## Add a profile

1. Create `profiles/<class>.nix`.
2. Add only imports, `my.<feature>.enable`, and `my.<feature>.users = lib.mkDefault config.my.accounts;`.
3. Import it from the host.

## Move a feature between system and user layers

1. Edit only that feature's module file (plus profile `users` lines if needed).
2. Move packages/config into `user`, or system options into `system`.
3. Run the build and `scripts/audit.sh`.

## Apply

Build and test without switching:

```sh
nixos-rebuild test --flake .#<host>
```

After checking the session, switch:

```sh
sudo nixos-rebuild switch --flake .#<host>
```

Never run `switch`, `boot`, or `test` from an agent.

## Live config edits

Linked files are read-only store symlinks by default, so changing them needs a
rebuild. On a development host, point `my.liveFilesRoot` at the checkout to
link configs from the working tree instead:

```nix
my.liveFilesRoot = "/path/to/cosmos";
```

Quickshell and Hyprland then pick up edits under `files/` through their normal
auto-reload, with no rebuild. This is development-only: the live system depends
on the checkout staying in place. Remove the option and switch to go back to
store links.
