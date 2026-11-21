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
    };
  };
}
