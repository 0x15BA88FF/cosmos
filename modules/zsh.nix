{ mkFeature, ... }@args: mkFeature args {
  name = "zsh";
  system = { pkgs, ... }: {
    environment.sessionVariables = {
      ZDOTDIR = "$HOME/.config/zsh";
      HISTFILE = "$HOME/.local/state/bash/history";
    };

    programs.zsh = {
      enable = true;
      enableCompletion = true;
      syntaxHighlighting.enable = true;
      interactiveShellInit = ''
        ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=5"
        ZSH_AUTOSUGGEST_STRATEGY="history completion"

        source ${pkgs.zsh-autosuggestions}/share/zsh-autosuggestions/zsh-autosuggestions.zsh

        eval "$(${pkgs.direnv}/bin/direnv hook zsh)"

        [ -z "$TMUX" ] && { tmux attach || exec tmux new-session; }

        preexec() { echo "" }

        bindkey "^E" end-of-line
        bindkey "^A" beginning-of-line
      '';
    };
  };
  user = { pkgs, ... }: {
    packages = [
      pkgs.tree
      pkgs.zsh-autosuggestions
    ];
    files.".config/zsh/.zshrc" = ../files/zsh/zshrc;
  };
}
