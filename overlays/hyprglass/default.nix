{
  lib,
  mkHyprlandPlugin,
  fetchFromGitHub,
  hyprland,
  wayland,
  wayland-scanner,
  pixman,
  libdrm,
}:
# HyprGlass: the refracting-glass window decoration the desktop's transparency
# is drawn with. Not in nixpkgs, which is the only reason this derivation
# exists -- `pkgs.hyprlandPlugins` carries thirteen plugins and this is not one
# of them, so there is nothing to override and the whole build is written out.
#
# **The version is pinned to Hyprland's, not chosen.** A Hyprland plugin is a
# shared object loaded into the compositor's own address space, so it is built
# against Hyprland's headers and is only loadable by the exact release it was
# built for. hyprglass checks this itself and *pauses* rather than crashing --
# `hyprctl hyprglass status` says "Paused: built for Hyprland 0.56, running
# 0.57" and draws nothing, which is the failure to expect after a Hyprland
# bump: glass silently gone, everything else fine.
#
# Upstream keeps a branch per Hyprland release and cuts releases from it, so
# the pairing is theirs to state and not ours to guess:
#
#   hyprland-0.56 branch -> v0.11.0  <- this, matching nixpkgs' Hyprland 0.56.2
#   main branch          -> v1.3.0      hyprland-git, needs 0.57
#
# So the newest hyprglass is deliberately *not* what this builds. v1.x wants
# Hyprland 0.57 and would pause on sight. When nixpkgs moves to 0.57, this
# needs the matching hyprglass release at the same time -- check
# `.hyprland-version` in the tag against `hyprland.version`, and read the
# config options again, because they do change between release lines.
mkHyprlandPlugin (finalAttrs: {
  pluginName = "hyprglass";
  version = "0.11.0";

  src = fetchFromGitHub {
    owner = "hyprnux";
    repo = "hyprglass";
    tag = "v${finalAttrs.version}";
    hash = "sha256-SOdn2s/oxf5v2VYHVmQvfvRIyyV9kFNvEBpQXkLCb+s=";
  };

  # wayland-scanner generates the hyprglass_item_v1 protocol the plugin embeds
  # as its own helper library; the rest is what its Makefile asks pkg-config
  # for. `hyprland` itself comes from mkHyprlandPlugin.
  nativeBuildInputs = [ wayland-scanner ];
  buildInputs = [
    wayland
    pixman
    libdrm
  ];

  # The Makefile works this out with `git describe` and falls back to the
  # string "dev". fetchFromGitHub leaves no .git behind, so without this the
  # version in `hyprctl plugin list` would be "dev" -- which upstream asks for
  # in bug reports, and is the one place the built version is visible at all.
  makeFlags = [ "HYPRGLASS_VERSION=${finalAttrs.version}" ];

  # No install target upstream: `make` leaves hyprglass.so in the source root.
  # The `lib` prefix is the convention Hyprland's own plugin packages follow.
  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib
    cp hyprglass.so $out/lib/libhyprglass.so

    runHook postInstall
  '';

  meta = {
    description = "Liquid-glass refraction decoration for Hyprland windows and layers";
    homepage = "https://github.com/hyprnux/hyprglass";
    license = lib.licenses.bsd3;
    platforms = lib.platforms.linux;
  };
})
