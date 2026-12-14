{ mkFeature, ... }@args:
mkFeature args {
  name = "session-env";
  system = _: {
    environment.localBinInPath = true;
    environment.sessionVariables = {
      CARGO_HOME = "$HOME/.local/share/cargo";
      RUSTUP_HOME = "$HOME/.local/share/rustup";
      BUN_INSTALL = "$HOME/.local/share/bun";
      NPM_CONFIG_CACHE = "$HOME/.cache/npm";
      CODEX_HOME = "$HOME/.local/share/codex";

      # Covers ~/.claude and ~/.claude.json both; Claude Code reads the pair
      # out of this one directory.
      CLAUDE_CONFIG_DIR = "$HOME/.local/share/claude";

      # libX11 compiles in ~/.compose-cache as the default.
      XCOMPOSECACHE = "$HOME/.cache/X11/xcompose";

      # No desktop use, so no separate Desktop folder for xdg-user-dirs-update
      # and file pickers to keep recreating.
      XDG_DESKTOP_DIR = "$HOME";
    };
  };
}
