# RULES

## 6. Rules

These go verbatim into RULES.md.

Placement

- P1 Software is user-level by default: a user part with packages and files.
- P2 A feature gets a system part only if at least one holds: (a) the machine cannot boot, connect, display or play audio without it (boot, kernel, filesystems, networking, graphics and audio stacks, display manager, firmware); (b) every account must have it (login shells registered in /etc/shells, nix settings, locale, time zone, base tooling); (c) NixOS only exposes it system-wide (services, daemons, firewall, udev, polkit, setuid wrappers, programs.<x> needing system integration, fonts, container runtimes, compositor session registration).
- P3 A feature needing both parts is still one file with both parts. When both parts exist, listing any account in users also activates the system part.
- P4 The system part holds only what P2 requires. Everything else about the feature (packages, config files) goes in the user part.
- P5 If P1 to P4 leave doubt, use the user part. It is the cheaper mistake to reverse.

Structure

- S1 One feature per file. File name = feature name = my.<name> (kebab-case). core.nix is the only non-feature module.
- S2 Flat: modules/, profiles/ and users/ contain no subdirectories. hosts/<hostname>/ is the only permitted second level. files/<feature>/ is data mirroring the target tree and may nest as the target requires.
- S3 Modules are auto-imported. A file name starting with _ is ignored. Never edit an import list to register a module.
- S4 A feature does nothing until enabled or given users. Only core.nix is always on.
- S5 Options: only enable and users by default. Add another option only when a second real use needs to vary something. Hardcode the rest.
- S6 Never wrap an upstream option one-to-one. Set the upstream option directly in the host.
- S7 Modules never name hosts, users or profiles, and never branch on hostname or username.
- S8 If feature A needs feature B's configuration, A's system part sets my.B.enable = lib.mkDefault true (and my.B.users = lib.mkDefault cfg.users if B has a user part). If A only needs a package, put the package in A's own packages. No hidden dependencies.

Files

- F1 Raw config lives in files/<feature>/ and is linked through files. Config of 5 lines or fewer may use pkgs.writeText inline.
- F2 One owner per target path. No feature writes beneath a path another feature links. A path defined twice is an evaluation error by design.
- F3 Linked files are read-only store symlinks by default. Only link config the app never rewrites; anything else stays unmanaged (non-goal). `my.liveFilesRoot` is a development-only override that links from a mutable checkout instead, so apps with config auto-reload pick up edits without a rebuild.
- F4 Targets are relative to $HOME, with no leading slash and no ...

Layers

- H1 Profiles contain only: imports of other profiles, my.<feature>.enable, and my.<feature>.users = lib.mkDefault config.my.accounts. No packages, raw config or logic.
- H2 hosts/<h>/default.nix holds imports (hardware, profiles, users), nixpkgs.hostPlatform, system.stateVersion, and per-host enables and overrides, at most 30 non-blank, non-comment lines. hardware.nix holds generated hardware config, bootloader, kernel modules, GPU/driver selection and disk specifics.
- H3 users/<name>.nix is the account definition plus my.accounts = [ "<name>" ]. No feature settings.
- H4 To give one account on a host a different set than the profile default, assign my.<feature>.users plainly in the host file; it overrides the mkDefault.
- H5 Enable in base only what every device class needs. Class-specific goes in the class profile. One-machine-only goes in the host.

Refactoring loop

- L1 Extract on the second use (second host, second profile, second copy), never the first. Exception: device-class profiles per D8.
- L2 A module with three options: check whether it is really two features.
- L3 The same set of enables on three hosts: make or extend a profile.
- L4 A file edited twice in a month for the same kind of change: give it an option or move it into files/.
- L5 Before creating a module, search for an existing one that nearly fits and extend it.
- L6 An option never set away from its default anywhere: delete it and hardcode. An option set to the same non-default value everywhere: change its default.
- L7 Moving a feature between system and user layers touches only that module file (plus profile users lines if needed).
- L8 Never mix refactors with behavior changes. One logical move per commit; build every host before each commit.
- L9 scripts/audit.sh must pass before every commit.

Quick placement lookup

- System: bootloader, kernel, filesystems, NetworkManager or networkd, pipewire, GPU drivers, display manager, bluetooth, printing, docker or podman, sshd, firewall, fonts, nix settings, locale, time zone.
- Both: compositor or WM (system registers the session, user holds config files), steam, zsh or fish (system registers the shell, user holds rc files).
- User: terminal emulator, browser, editor, CLI tools, git, ssh client config, media apps, dev toolchains, launcher and bar configs.
