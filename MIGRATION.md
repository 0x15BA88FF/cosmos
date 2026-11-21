# MIGRATION — NixOS config restructure (Phase 0 inventory)

Status: **Phase 0 only. No repo files changed except this one. Waiting for approval.**
Owner: Pascal · Prepared 2026-11-21 · Target spec: "NixOS Config Rebuild: Agent Spec v1"

---

## 0. Verified baseline (what is actually here)

These facts were checked by reading the repo and running read-only commands. They differ from the spec's assumed starting state.

| Fact | Verified value |
| --- | --- |
| Branch | `main` (no `restructure` branch yet) |
| HEAD | `d691b29 ggs` |
| Working tree | **Dirty and mid-restructure**: ~276 files changed vs HEAD, staged and unstaged |
| Host(s) | `hosts/lpt-voyager/` only (no `stellar`) |
| Host class | laptop (name `lpt-*`, `vmd`/`nvme`, battery/upower, zram, power-profiles-daemon) |
| User | `null` only |
| Current running system | `nixos-system-lpt-voyager-26.11.20260816.e5bdc4a` |
| nixpkgs locked rev | `e5bdc4a41d4c072fe1e3787eaa0320a384741d44` (`nixos-unstable`) |
| Nix version | 2.34.8 |
| `profiles/` directory | **Does not exist in the working tree**, but is staged in the index |
| Flake evaluation | **Fails** (see below) |
| Home Manager code in working tree | **None** (only a transitive node in `flake.lock`) |
| Home Manager in HEAD | Present (old `users/null/configurations.nix`, `modules` HM tree) |

### Why the flake currently does not evaluate

```
error: undefined variable 'lib'
at hosts/lpt-voyager/default.nix:125:20
```

`hosts/lpt-voyager/default.nix` is written as `{ ... }:` but uses `lib` and `pkgs` without naming them. In Nix, `{ ... }` accepts extra module arguments but does **not** bind them to variables.

Additionally, `hosts/lpt-voyager/default.nix` imports `../../profiles/stellar.nix`, which is staged but deleted in the working tree, so it is absent from any flake evaluation.

This means there is **no currently-evaluating baseline**. Phase 1 must include the smallest fix to make the host evaluate again (naming `lib`/`pkgs` and restoring/creating the profile import), and that fix must be reported as a deviation.

---

## 1. Current architecture (working tree) vs target

| Area | Current implementation | Target (spec) | Rule / decision |
| --- | --- | --- | --- |
| Flake | `flake.nix` builds hosts via `lib/default.nix`, includes agenix + disko modules, overlays, `allowUnfree` | `flake.nix` auto-discovers `hosts/*`, imports `./modules`; keep all inputs/outputs | D6, D9 |
| Module loading | `lib/modules.nix` scans nested `modules/<name>/default.nix`, generates `modules.<name>.enable`, `modules.enable` list | `modules/default.nix` auto-imports **flat** `modules/*.nix`; `mkFeature` | S1–S4 |
| Feature shape | Hand-written `options.modules.<name>.enable` + `config = mkIf ...` | `mkFeature` with `my.<name>`, optional `enable` / `users` | D3, D4 |
| Dotfiles | `lib/dotfiles.nix` option + `users/null.nix` renders tmpfiles `d`/`L+` | `my.userFiles` written by `mkFeature`, rendered only in `modules/core.nix` | D2 |
| User | `users/null.nix` contains account **and** all feature enables, env vars, dotfile application | `users/<name>.nix` = account only + `my.accounts` | D7, H3 |
| Profiles | Staged `profiles/*.nix` but absent from working tree; host imports `profiles/stellar.nix` | Flat `profiles/base.nix` + class profile | D8, H1 |
| Host | `hosts/lpt-voyager/default.nix` holds boot, services, modules list, nix settings, stateVersion | Host holds only imports, hostPlatform, stateVersion, per-host enables/overrides | H2 |
| Hardware | `hardware.nix` + separate `disko.nix` + unused `disko-btrfs.nix` | `hosts/<h>/hardware.nix` only | H2 |
| Overlays | `overlays/` (devctl, helium, zen-browser, opencode-v2) | Keep (not mentioned in target layout, but required by packages) | D9 |
| Home Manager | No code in working tree; transitive lock node via agenix | None anywhere | D1, A4 |

---

## 2. Feature inventory (65 existing feature dirs + 1 empty file)

Legend for **Layer**: `S` = system part, `U` = user part, `B` = both. "Current" is how it is implemented today; "Proposed" follows P1–P5.

| # | Feature | Current file | Current | Proposed | Target file | Rule | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | alacritty | `modules/alacritty/default.nix` | S pkg | U | `modules/alacritty.nix` | P1 | Terminal emulator. |
| 2 | anki | `modules/anki/default.nix` | S pkg | U | `modules/anki.nix` | P1 | |
| 3 | antigravity-cli | `modules/antigravity-cli/default.nix` | S pkg | U | `modules/antigravity-cli.nix` | P1 | |
| 4 | atuin | `modules/atuin/default.nix` | S `programs.atuin` + dotfile | B | `modules/atuin.nix` | P3/P4 | System part keeps `programs.atuin.enable`; config becomes `files/atuin/config.toml`. Verify whether the NixOS module starts a daemon. |
| 5 | audacity | `modules/audacity/default.nix` | S pkg | U | `modules/audacity.nix` | P1 | |
| 6 | audio | `modules/audio/default.nix` | S (pipewire, rtkit) | S | `modules/audio.nix` | P2(a) | Machine cannot play audio without it. |
| 7 | blender | `modules/blender/default.nix` | S pkg | U | `modules/blender.nix` | P1 | |
| 8 | bluetooth | `modules/bluetooth/default.nix` | S (hardware, blueman, mpris proxy) | S | `modules/bluetooth.nix` | P2(a/c) | udev/daemon/service. |
| 9 | brave | `modules/brave/default.nix` | S pkg | U | `modules/brave.nix` | P1 | |
| 10 | btop | `modules/btop/default.nix` | S pkg + dotfile | U | `modules/btop.nix` | P1 | Config may be rewritten by btop's "save config"; see Unmanaged. |
| 11 | claude-code | `modules/claude-code/default.nix` | S pkg | U | `modules/claude-code.nix` | P1 | |
| 12 | clipcat | `modules/clipcat/default.nix` | S pkg + systemd user svc + dotfile | B | `modules/clipcat.nix` | P3/P4 | Service is NixOS config (P2c); package/config user. |
| 13 | codex | `modules/codex/default.nix` | S pkg + session var | B | `modules/codex.nix` | P2(b)/P4 | `CODEX_HOME` is system-wide session env today; package user. See env decision. |
| 14 | curl | `modules/curl/default.nix` | S pkg | U | `modules/curl.nix` | P1 | Base tooling, but no P2 requirement. |
| 15 | cursor-cli | `modules/cursor-cli/default.nix` | S pkg | U | `modules/cursor-cli.nix` | P1 | |
| 16 | darktable | `modules/darktable/default.nix` | S pkg | U | `modules/darktable.nix` | P1 | |
| 17 | devctl | `modules/devctl/default.nix` | S pkg (overlay) | U | `modules/devctl.nix` | P1 | Overlay stays in `overlays/`. |
| 18 | direnv | `modules/direnv/default.nix` | S pkg + dotfile | U | `modules/direnv.nix` | P1 | `zsh` sources `pkgs.direnv` by store path; keep consistent. |
| 19 | discord | `modules/discord/default.nix` | S pkg (`vesktop`) | U | `modules/discord.nix` | P1 | |
| 20 | easyeffects | `modules/easyeffects/default.nix` | S pkg + systemd user svc | B | `modules/easyeffects.nix` | P3/P4 | Service is system config. |
| 21 | flameshot | `modules/flameshot/default.nix` | S pkg + systemd user svc + dotfile | B | `modules/flameshot.nix` | P3/P4 | **F3 risk**: Flameshot rewrites `flameshot.ini` on exit. Verify before linking. |
| 22 | flatpak | `modules/flatpak/default.nix` | S `services.flatpak` | S | `modules/flatpak.nix` | P2(c) | |
| 23 | fonts | `modules/fonts/default.nix` | S `fonts.packages` | S | `modules/fonts.nix` | P2(c) | |
| 24 | ghostty | `modules/ghostty/default.nix` | S pkg + dotfile (full module, always on) | U | `modules/ghostty.nix` | P1/S4 | Currently no `enable` option and is always imported; must become opt-in. |
| 25 | gimp | `modules/gimp/default.nix` | S pkg | U | `modules/gimp.nix` | P1 | |
| 26 | git | `modules/git/default.nix` | S pkg + `/etc/gitconfig` + hook + dotfile | B | `modules/git.nix` | P2(b)/P3 | System part keeps global hooks; user part keeps package + `~/.config/git/config`. Hook script moves to `files/git/` or a small package. |
| 27 | github-cli | `modules/github-cli/default.nix` | S pkg | U | `modules/github-cli.nix` | P1 | |
| 28 | godot | `modules/godot/default.nix` | S pkg | U | `modules/godot.nix` | P1 | |
| 29 | helium | `modules/helium/default.nix` | S pkg (overlay) | U | `modules/helium.nix` | P1 | Browser profile data is unmanaged. |
| 30 | hyprland | `modules/hyprland/default.nix` | S `programs.hyprland` + services + `/etc/xdg` + dotfile | B | `modules/hyprland.nix` | P3/P4 | Session registration/system services stay system; config user. |
| 31 | imv | `modules/imv/default.nix` | S pkg | U | `modules/imv.nix` | P1 | |
| 32 | kanata | `modules/kanata/default.nix` | S service/udev/polkit/uinput + pkg + script + group | B | `modules/kanata.nix` | P2(c)/P3 | System part is large and justified; user part = package + `kanata-toggle`. Group membership lives in `users/null.nix`. |
| 33 | kdenlive | `modules/kdenlive/default.nix` | S pkg | U | `modules/kdenlive.nix` | P1 | |
| 34 | krita | `modules/krita/default.nix` | S pkg | U | `modules/krita.nix` | P1 | |
| 35 | latex | `modules/latex/default.nix` | S pkgs | U | `modules/latex.nix` | P1 | |
| 36 | localsend | `modules/localsend/default.nix` | S `programs.localsend` (full module, always on) | S | `modules/localsend.nix` | P2(c)/S4 | Must become opt-in; NixOS module provides system integration/firewall. |
| 37 | lunar-client | `modules/lunar-client/default.nix` | S pkg | U | `modules/lunar-client.nix` | P1 | |
| 38 | lutris | `modules/lutris/default.nix` | S pkgs | U | `modules/lutris.nix` | P1 | Includes wine/gamemode/winetricks. |
| 39 | mousepad | `modules/mousepad/default.nix` | S pkg | U | `modules/mousepad.nix` | P1 | |
| 40 | mpv | `modules/mpv/default.nix` | S pkg + dotfiles (scripts/font) | U | `modules/mpv.nix` | P1 | `fetchzip` stays in module; files under `files/mpv/`. |
| 41 | nautilus | `modules/nautilus/default.nix` | S pkg | U | `modules/nautilus.nix` | P1 | |
| 42 | neru | `modules/neru/default.nix` | S pkg + systemd user svc | B | `modules/neru.nix` | P3/P4 | |
| 43 | network | `modules/network/default.nix` | S NetworkManager + firewall | S | `modules/network.nix` | P2(a) | |
| 44 | nvim | `modules/nvim/default.nix` | S pkgs + `EDITOR` var + config | B | `modules/nvim.nix` | P2(b)/P4 | System part keeps `EDITOR`; user part keeps editor/toolchain packages and config. |
| 45 | obsidian | `modules/obsidian/default.nix` | S pkg | U | `modules/obsidian.nix` | P1 | |
| 46 | obs-studio | `modules/obs-studio/default.nix` | S `programs.obs-studio` + plugins | U (verify) | `modules/obs-studio.nix` | P1 | `programs.obs-studio` may provide system wrapper/plugin integration. Preserve if user package is not equivalent. |
| 47 | opencode | `modules/opencode/default.nix` | S pkg (overlay `opencode-v2`) | U | `modules/opencode.nix` | P1 | |
| 48 | pi-coding-agent | `modules/pi-coding-agent/default.nix` | S pkg | U | `modules/pi-coding-agent.nix` | P1 | |
| 49 | prism-launcher | `modules/prism-launcher/default.nix` | S pkg | U | `modules/prism-launcher.nix` | P1 | |
| 50 | qemu | `modules/qemu/default.nix` | S pkg | U | `modules/qemu.nix` | P1 | No libvirtd configured. |
| 51 | quickshell | `modules/quickshell/default.nix` | S pkgs + `udisks2` + dotfiles + wallpapers | B | `modules/quickshell.nix` | P2(c)/P3 | `udisks2` daemon stays system; packages/config/wallpapers user. |
| 52 | rmpc | `modules/rmpc/default.nix` | S pkg | U | `modules/rmpc.nix` | P1 | |
| 53 | slack | `modules/slack/default.nix` | S pkg | U | `modules/slack.nix` | P1 | |
| 54 | ssh | `modules/ssh/default.nix` | S `programs.ssh` (agent + `/etc/ssh/ssh_config`) | B (verify) | `modules/ssh.nix` | P2(c)/P4 | Quick lookup says ssh client config is user-level. Moving `/etc` config to `~/.ssh/config` is behavior-equivalent for one user; decide under Needs decision. |
| 55 | starship | `modules/starship/default.nix` | S `programs.starship` + settings | U | `modules/starship.nix` | P1 | Shell prompt is user-level; settings become `files/starship/starship.toml`. |
| 56 | steam | `modules/steam/default.nix` | S `programs.steam` | B | `modules/steam.nix` | P3/P4 | System part needed for Steam integration; user part currently empty. |
| 57 | sway | `modules/sway/default.nix` | S `programs.sway` + services + dotfile | B | `modules/sway.nix` | P3/P4 | Session registration/system services stay system; config user. |
| 58 | tmux | `modules/tmux/default.nix` | S `programs.tmux` + scripts + dotfile (full module, always on) | U (verify) | `modules/tmux.nix` | P1/S4 | Must become opt-in. `programs.tmux` may only install a package; verify before dropping. |
| 59 | vim | `modules/vim/default.nix` | S pkg | U | `modules/vim.nix` | P1 | |
| 60 | voxtype | `modules/voxtype/default.nix` | S pkg | U | `modules/voxtype.nix` | P1 | |
| 61 | xdg | `modules/xdg/default.nix` | S portals | S | `modules/xdg.nix` | P2(c) | |
| 62 | yazi | `modules/yazi/default.nix` | S `programs.yazi` + dotfiles/plugins | U | `modules/yazi.nix` | P1 | Verify `programs.yazi` adds nothing system-wide. |
| 63 | zathura | `modules/zathura/default.nix` | S pkg + dotfile | U | `modules/zathura.nix` | P1 | |
| 64 | zen-browser | `modules/zen-browser/default.nix` | S pkg (overlay) | U | `modules/zen-browser.nix` | P1 | Browser profile data is unmanaged. |
| 65 | zotero | `modules/zotero/default.nix` | S pkg | U | `modules/zotero.nix` | P1 | |
| 66 | zsh | `modules/zsh/default.nix` | S `programs.zsh` + pkgs + env + dotfile (full module, always on) | B | `modules/zsh.nix` | P2(b)/P3 | System registers shell; rc file user. Must become opt-in. |
| — | dev | `modules/dev.nix` | empty module | delete | — | S1 | No behavior. |

### Features implied by the host that do not exist as modules yet

| Feature | Current location | Proposed | Target file | Rule | Notes |
| --- | --- | --- | --- | --- | --- |
| ssh-server | `hosts/lpt-voyager/default.nix` (`services.openssh`) | S | `modules/ssh-server.nix` | P2(c) | Index already had `modules/openssh/default.nix` (deleted in worktree). |
| tailscale | host (`services.tailscale`) | S | `modules/tailscale.nix` | P2(c) | Index had it (deleted in worktree). |
| docker | host (`virtualisation.docker`) | S | `modules/docker.nix` | P2(c) | Index had it (deleted in worktree). |
| ly | host (`services.displayManager.ly`) | S | `modules/ly.nix` | P2(c) | Index had it (deleted in worktree). Display manager. |
| power | host (`zramSwap`, `upower`, `power-profiles-daemon`) | S | `modules/power.nix` | P2(a)/H5 | Laptop class. Bundled so `laptop.nix` stays enable-only (H1). See Needs decision. |
| nix-settings | host (`nix.gc`, `nix.optimise`, `nix.settings`, `autoUpgrade`) | S | `modules/nix-settings.nix` | P2(b) | Base profile. |
| time | host (`services.automatic-timezoned`) | S | `modules/time.nix` | P2(b) | Base profile. |
| nix-ld | `users/null.nix` (`programs.nix-ld`) | S | `modules/nix-ld.nix` | P2(b) | Needed by prebuilt binaries; every account. |
| session-env | `users/null.nix` (`environment.sessionVariables`, `environment.localBinInPath`) | S | `modules/session-env.nix` | P2(b) | `CARGO_HOME`, `RUSTUP_HOME`, `BUN_INSTALL`, `NPM_CONFIG_CACHE`, `EDITOR`, `ZDOTDIR`, `HISTFILE`, `CODEX_HOME`, `ATUIN_CONFIG_DIR`. See env decision. |
| splash | host boot (`consoleLogLevel`, `kernelParams`, `plymouth`) | host | `hosts/lpt-voyager/hardware.nix` | H2 | Boot specifics, not a feature. |
| stateVersion | host | host | `hosts/lpt-voyager/default.nix` | H2 | Keep `25.05` (D9). |
| hostPlatform | `hardware.nix` | host | `hosts/lpt-voyager/hardware.nix` | H2 | Keep `x86_64-linux`. |

---

## 3. Host / system inventory

| Item | Current file | Proposed target | Rule | Notes |
| --- | --- | --- | --- | --- |
| `networking.hostName = "lpt-voyager"` | `hosts/lpt-voyager/default.nix` | `flake.nix` sets from directory name | D6 | Remove from host. |
| `boot.*` (consoleLogLevel, initrd.verbose, kernelParams, loader.efi, loader.grub, plymouth) | host | `hosts/lpt-voyager/hardware.nix` | H2 | Bootloader/kernel/disk specifics. |
| `hardware.opentabletdriver.enable` | host | `hardware.nix` | H2 | Device-specific. |
| `hardware.graphics.enable` (mkDefault) | host | `hardware.nix` | H2 | GPU/driver selection. |
| `hardware.graphics.enable32Bit`, `extraPackages` | HEAD only (old stellar) | `hardware.nix` if still wanted | H2 | Not in current worktree host; do not add silently. |
| `zramSwap.enable` | host | `my.power.enable` | H5/P2 | Laptop class. |
| `services.upower.enable` | host | `my.power.enable` | H5/P2 | Also set by hyprland; avoid duplicate ownership. |
| `services.power-profiles-daemon.enable` | host | `my.power.enable` | H5/P2 | |
| `services.automatic-timezoned.enable` | host | `my.time.enable` | P2(b) | |
| `services.openssh.*` | host | `my.ssh-server.enable` | P2(c) | |
| `services.tailscale.enable` | host | `my.tailscale.enable` | P2(c) | |
| `services.displayManager.ly.*` | host | `my.ly.enable` | P2(c) | |
| `virtualisation.docker.enable` | host | `my.docker.enable` | P2(c) | |
| `nix.gc`, `nix.optimise`, `nix.settings` | host | `my.nix-settings.enable` | P2(b) | |
| `system.autoUpgrade.enable` | host | `my.nix-settings.enable` | P2(b) | |
| `system.stateVersion = mkDefault "25.05"` | host | host (plain value) | H2/D9 | Keep value. |
| `nixpkgs.hostPlatform = mkDefault "x86_64-linux"` | `hardware.nix` | `hardware.nix` | H2 | Keep. |
| `modules.enable = [...]` | host | profiles + host overrides | H1/H2/D10 | Split into base/laptop/per-host. |
| `user.null.enable = true` | host | `users/null.nix` + `my.accounts` | D7 | |
| `nixpkgs.overlays` / `allowUnfree` | `lib/default.nix` | keep in flake/lib | D9 | |
| agenix + disko modules | `lib/default.nix` | keep in flake | D9 | |
| `disko.nix` | `hosts/lpt-voyager/disko.nix` | fold into `hardware.nix` | H2 | See Needs decision. |
| `disko-btrfs.nix` | `hosts/lpt-voyager/disko-btrfs.nix` | unused; delete or keep | — | See Needs decision. |

---

## 4. Home Manager inventory

### Working tree (current)
- **No references** to `home-manager`, `programs.home-manager`, `home.file`, `xdg.configFile`, or `home.packages` outside `flake.lock`.
- No `home-manager` root input.
- No HM module imported.

### `flake.lock`
- `home-manager` node exists **transitively** as an input of `agenix` (`agenix.inputs.home-manager`), together with `darwin` (nix-darwin) and `systems`.
- Root inputs are only `agenix`, `disko`, `nixpkgs`.

### HEAD (history only, already removed in the working tree)
- `users/null/configurations.nix`: `programs.home-manager.enable = true`, `import (import ../../modules).home`, `modules.home.*` enables, `modules.shared.stylix.enable = true`, `home.username/stateVersion/homeDirectory`.
- `systems/stellar/configuration.nix`: `environment.systemPackages` included `pkgs.home-manager`; `modules.system.*` / `modules.shared.*` toggles.
- Old `modules/` tree was an HM module tree.

### Migration action
- No HM code to convert in the working tree.
- The only open question is the transitive `home-manager` lock node (see Needs decision N4). Removing it would require changing the agenix input graph, which conflicts with D9 ("keep all other inputs exactly as they are").

---

## 5. Dotfiles currently managed (repo → home)

All are currently applied by `users/null.nix` through `systemd.tmpfiles.settings."11-user-null"` using `d` for parent dirs and `L+` for links. Target: `my.userFiles`, rendered in `modules/core.nix`.

| Target (relative to `$HOME`) | Current source | Feature | Proposed source | F3 status |
| --- | --- | --- | --- | --- |
| `.config/atuin/config.toml` | `modules/atuin/config.toml` | atuin | `files/atuin/config.toml` | Likely read-only; verify. |
| `.config/btop/btop.conf` | `modules/btop/btop.conf` | btop | `files/btop/btop.conf` | btop can save config; verify. |
| `.config/clipcat/clipcatd.toml` | `modules/clipcat/clipcatd.toml` | clipcat | `files/clipcat/clipcatd.toml` | Likely read-only. |
| `.config/direnv/config.toml` | `modules/direnv/config.toml` | direnv | `files/direnv/config.toml` | Read-only. |
| `.config/flameshot/flameshot.ini` | `modules/flameshot/flameshot.ini` | flameshot | `files/flameshot/flameshot.ini` | **Rewrites on exit** — candidate for Unmanaged. |
| `.config/ghostty/config` | `modules/ghostty/config` | ghostty | `files/ghostty/config` | Read-only. |
| `.config/git/config` | `modules/git/gitconfig` | git | `files/git/config` | Read-only. |
| `.config/hypr/hyprland.lua` | `modules/hyprland/hyprland.lua` | hyprland | `files/hyprland/hyprland.lua` | Read-only. |
| `.config/mpv/scripts/modern.lua` | `fetchzip` output | mpv | `files/mpv/scripts/modern.lua` (or store path) | Read-only. |
| `.config/mpv/scripts/mpris.so` | `pkgs.mpvScripts.mpris` | mpv | store path via `files` | Read-only. |
| `.config/mpv/fonts/Material-Design-Iconic-Font.ttf` | `fetchzip` output | mpv | `files/mpv/fonts/...` | Read-only. |
| `.config/quickshell/default` | `modules/quickshell/quickshell/` (dir) | quickshell | `files/quickshell/` | Read-only. |
| `Pictures/Wallpapers` | `assets/wallpapers/` (dir) | quickshell | `files/quickshell/wallpapers/` or keep `assets/` | Read-only. |
| `.config/sway/config` | `modules/sway/config` | sway | `files/sway/config` | Read-only. |
| `.config/tmux/tmux.conf` | `modules/tmux/tmux.conf` | tmux | `files/tmux/tmux.conf` | Read-only. |
| `.config/yazi/yazi.toml` | `modules/yazi/yazi.toml` | yazi | `files/yazi/yazi.toml` | Read-only. |
| `.config/yazi/keymap.toml` | `modules/yazi/keymap.toml` | yazi | `files/yazi/keymap.toml` | Read-only. |
| `.config/yazi/plugins/mount.yazi` | `pkgs.yaziPlugins.mount` | yazi | store path via `files` | Read-only. |
| `.config/yazi/plugins/recycle-bin.yazi` | `pkgs.yaziPlugins.recycle-bin` | yazi | store path via `files` | Read-only. |
| `.config/zathura/zathurarc` | `modules/zathura/zathurarc` | zathura | `files/zathura/zathurarc` | Read-only. |
| `.config/zsh/.zshrc` | `modules/zsh/zshrc` | zsh | `files/zsh/.zshrc` | Read-only. |

### Non-home system files
| Target | Current source | Feature | Notes |
| --- | --- | --- | --- |
| `/etc/gitconfig` | inline in `modules/git/default.nix` | git | Global `hooksPath`. |
| `/etc/git/hooks/pre-commit` | `modules/git/hooks/pre-commit.nix` | git | gitleaks hook; keep as a small package or `files/git/hooks/`. |
| `/etc/xdg/hypr/hypridle.conf` | inline in `modules/hyprland/default.nix` | hyprland | Generated from options; keep system part. |

> Home-directory contents were **not** inspected or modified. A7 (preflight) is the only place that will check for existing files at these targets.

---

## 6. Unmanaged items / F3 risks

These are either app-managed state or configs that apps may rewrite. They are candidates to stay unmanaged (non-goal) rather than be linked read-only.

| Item | Why | Proposed handling |
| --- | --- | --- |
| Flameshot `flameshot.ini` | Flameshot writes settings on exit | Leave unmanaged or verify it never rewrites the linked file. |
| btop `btop.conf` | btop has an in-app "save config" action | Keep linked if user never saves from btop; otherwise unmanaged. |
| atuin config | atuin may write config/state | Verify; likely config read-only, history is separate. |
| yazi state (`~/.local/state/yazi`) | Runtime state, not config | Not linked. |
| Browser profiles (`zen-browser`, `helium`, `brave`) | App-managed profile dirs | Unmanaged. |
| Steam, Lutris, Prism, Discord/Vesktop, Obsidian, Zotero, OBS, Godot, Krita, GIMP, Blender, Darktable, Kdenlive, QEMU | App-managed state/settings | Unmanaged unless a specific config file is known safe. |
| SSH keys (`~/.ssh/id_ed25519`) | Secret, referenced by `programs.ssh` | Never committed; leave in place. |
| Git identity (`name`/`email`) | In `modules/git/gitconfig` today | Move to `files/git/config` unchanged. |

---

## 7. Needs decision (cannot be settled by D1–D10 + rules)

**N1. Baseline: which tree do we restructure?**
The working tree is a large, uncommitted WIP that does not evaluate; HEAD is the older Home-Manager design. Options:
- (a) **Recommended:** branch `restructure` from the current working tree, preserve the WIP, and fix the two baseline breakages in Phase 1.
- (b) Start from HEAD and redo the WIP (loses the current module/config work).
- (c) Commit the WIP as-is first (it does not build), then branch.
Approval needed before any change.

**N2. Host name.** Spec says `stellar`; the actual and running host is `lpt-voyager`. Proposal: keep `lpt-voyager` (D6) and treat "stellar" as stale spec text. Confirm no `stellar` host is required.

**N3. Device class.** Proposal: `lpt-voyager` is a laptop → create `profiles/base.nix` + `profiles/laptop.nix` only (D8). Confirm.

**N4. Home Manager in `flake.lock`.** D1/A4 say "no node in flake.lock"; D9 says keep all other inputs. The `home-manager` node is transitive via `agenix`. Options:
- (a) **Recommended:** keep agenix unchanged, interpret A4 as "no direct HM input/module/usage", document the transitive node.
- (b) Override agenix's `home-manager` input to remove the node (changes the input graph; needs `nix flake lock`).
- (c) Drop agenix (out of scope, secrets non-goal, but D9 says keep).
Approval needed.

**N5. Device-class settings vs H1.** `zramSwap`, `upower`, `power-profiles-daemon`, `automatic-timezoned`, nix settings and `environment.localBinInPath` are upstream one-to-one options, but H1 says profiles contain only `my.<feature>.enable`/`users`. Proposal: bundle them into small features (`my.power`, `my.nix-settings`, `my.time`, `my.session-env`) so profiles stay enable-only. Alternative: relax H1 to allow these upstream options in class profiles. Choose one.

**N6. Disko.** Target layout allows only `hosts/<h>/default.nix` + `hardware.nix`. Proposal: fold `disko.nix` into `hardware.nix`, delete unused `disko-btrfs.nix`. Confirm (this deletes WIP work).

**N7. WIP module system removal.** Phase 1–3 will replace `lib/default.nix`, `lib/modules.nix`, `lib/dotfiles.nix`, nested `modules/<name>/default.nix`, and `modules.enable` with the flat `mkFeature` design. Confirm that this full rewrite is expected (it is the spec's core), not an incremental adaptation of the WIP.

**N8. SSH client placement.** Current `programs.ssh` writes `/etc/ssh/ssh_config` and starts a system agent. Quick lookup says SSH client config is user-level. Options: (a) keep system part to preserve exact behavior; (b) move config to `~/.ssh/config` and package to user, keeping agent via system. Proposal: (a) system part, because D9 prioritizes no behavior change; record as judgment. Confirm if you want it user-level.

**N9. System-wide environment variables.** `CARGO_HOME`, `RUSTUP_HOME`, `BUN_INSTALL`, `NPM_CONFIG_CACHE`, `EDITOR`, `ZDOTDIR`, `HISTFILE`, `CODEX_HOME`, `ATUIN_CONFIG_DIR` are currently `environment.sessionVariables` (system-wide). The spec's non-goal is *per-user* env vars. Proposal: keep them system-wide in `my.session-env` to preserve behavior. Alternative: drop or move into files. Confirm.

**N10. Conditional group memberships.** `users/null.nix` adds `uinput`, `docker`, `networkmanager` conditionally on features. H3 says user files contain the account only. Proposal: hardcode the groups that match `lpt-voyager`'s enabled features (`wheel`, `input`, `kanata`, `uinput`, `docker`, `networkmanager`) and let future hosts override groups if needed. Confirm.

**N11. `programs.*` features that could become user packages.** `obs-studio`, `tmux`, `yazi`, `starship`, `atuin`, `ssh` currently use NixOS `programs.*`. Moving them to user packages may change system integration. Proposal: verify each against nixpkgs; keep the system part where the module does more than install a package, move to user where it only installs. No approval needed unless you want a blanket rule.

**N12. Wallpapers location.** Proposal: move `assets/wallpapers/` under `files/quickshell/wallpapers/` so F1/F2 hold. Alternative: keep `assets/` as a shared data dir. Confirm.

---

## 8. Deviations from the spec's assumed starting state

1. Host is `lpt-voyager`, not `stellar`.
2. `profiles/` does not exist in the working tree (staged but deleted); the host imports a missing profile.
3. The working tree already removed Home Manager code; HEAD still has it.
4. Home Manager remains only as a transitive `flake.lock` node through agenix.
5. The current module system is a nested-directory loader (`lib/modules.nix`), not flat `mkFeature`.
6. The working tree does not evaluate (unbound `lib`/`pkgs`, missing profile import).
7. `disko` is present as an input and host file, although the spec lists disko as a non-goal; D9 says keep inputs.
8. `modules/dev.nix` is empty.
9. Four modules (`ghostty`, `localsend`, `tmux`, `zsh`) are "full modules" imported unconditionally, with no `enable` option.

---

## 9. Proposed phase mapping (after approval)

- **Phase 1 — skeleton:** add `lib/mk-feature.nix`, `modules/default.nix`, `modules/core.nix`; rewrite `flake.nix` per section 5 while keeping agenix/disko/overlays; fix the baseline `lib`/`pkgs` binding and temporary profile import; keep legacy modules importable; build.
- **Phase 2 — hardware/users:** fold hardware + boot + disko into `hosts/lpt-voyager/hardware.nix`; create `users/null.nix` (account + `my.accounts`); build.
- **Phase 3 — features:** convert features one at a time in the order system essentials → services → user software → desktop; build + `diff-closures` + commit each.
- **Phase 4 — HM:** no code conversion needed; resolve N4 and run `nix flake lock` without updating other inputs.
- **Phase 5 — profiles:** create `profiles/base.nix` + `profiles/laptop.nix`; reduce host to H2.
- **Phase 6 — docs/audit/cleanup:** write `RULES.md`, `AGENTS.md`, `README.md`, `scripts/audit.sh`, `templates/`; delete legacy; run A1–A7.

---

## 10. Approval gate

No implementation has started. Please approve or amend **N1–N12** above. Once approved, I will create branch `restructure` and begin Phase 1, building after every step and committing per the spec.
