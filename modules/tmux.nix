{ mkFeature, ... }@args:
mkFeature args {
  name = "tmux";
  system = _: {
    programs.tmux.enable = true;
  };
  user =
    { pkgs, ... }:
    let
      cht = pkgs.writeShellApplication {
        name = "cht.sh";
        runtimeInputs = [
          pkgs.fzf
          pkgs.tmux
          pkgs.curl
          pkgs.less
        ];
        text = ''
          if [[ -z ''${TMUX:-} ]]; then
            echo "cht.sh: must be run inside tmux" >&2
            exit 1
          fi

          lang=$(curl -s cht.sh/:list | fzf --prompt="Language/tool: ") || exit 0
          topics=$(curl -sf "https://cht.sh/$lang/:list" 2>/dev/null) || true

          if [[ -n $topics ]]; then
            topic=$(printf '%s\n' "$topics" | fzf --prompt="Topic: ") || exit 0
          else
            topic=$(printf '\n' | fzf --print-query --prompt="Query for $lang: ") || exit 0
          fi

          if [[ -n $topic ]]; then
            cmd="curl -s 'https://cht.sh/$lang/$topic' | less -R"
          else
            cmd="curl -s 'https://cht.sh/$lang' | less -R"
          fi

          tmux split-window -h "$cmd"
        '';
      };

      sessionizer = pkgs.writeShellApplication {
        name = "sessionizer";
        runtimeInputs = [
          pkgs.tmux
          pkgs.fzf
        ];
        text = ''
          if [[ -z ''${TMUX:-} ]]; then
            echo "sessionizer: must be run inside tmux" >&2
            exit 1
          fi

          session=$(tmux list-sessions -F '#S' | fzf --prompt="Select session: ") || exit 0
          [[ -z $session ]] && exit 0

          tmux switch-client -t "$session"
        '';
      };

      devSessionizer = pkgs.writeShellApplication {
        name = "dev-sessionizer";
        runtimeInputs = [
          pkgs.tmux
          pkgs.fzf
          pkgs.devctl
        ];
        text = ''
          if [[ -z ''${TMUX:-} ]]; then
            echo "dev-sessionizer: must be run inside tmux" >&2
            exit 1
          fi

          root=$(devctl path)
          project=$(devctl find . | fzf --prompt="Select project: ") || exit 0
          [[ -z $project ]] && exit 0

          session=$(basename "$project" | tr '.' '*' | tr -cd '[:alnum:]*-' | cut -c1-50)

          if tmux has-session -t "$session" 2>/dev/null; then
            tmux switch-client -t "$session"
          else
            tmux new-session -ds "$session" -c "$root/$project" -n main
            tmux switch-client -t "$session"
          fi
        '';
      };

      fileSessionizer = pkgs.writeShellApplication {
        name = "file-sessionizer";
        runtimeInputs = [
          pkgs.tmux
          pkgs.yazi
        ];
        text = ''
          if [[ -z ''${TMUX:-} ]]; then
            echo "file-sessionizer: must be run inside tmux" >&2
            exit 1
          fi

          tmux has-session -t yazi 2>/dev/null || tmux new-session -ds yazi -c "$HOME" yazi
          tmux switch-client -t yazi
        '';
      };

      researchSessionizer = pkgs.writeShellApplication {
        name = "research-sessionizer";
        runtimeInputs = [
          pkgs.tmux
          pkgs.fzf
        ];
        text = ''
          if [[ -z ''${TMUX:-} ]]; then
            echo "research-sessionizer: must be run inside tmux" >&2
            exit 1
          fi

          RESEARCH_DIR="''${RESEARCH_DIR:-$HOME/Research}"

          mkdir -p "$RESEARCH_DIR"

          selected=$(find "$RESEARCH_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | fzf --prompt="Select research: ") || exit 0
          [[ -z $selected ]] && exit 0

          name="$selected"
          session="research-''${name//[^a-zA-Z0-9_-]/_}"

          if tmux has-session -t "$session" 2>/dev/null; then
            tmux switch-client -t "$session"
          else
            tmux new-session -ds "$session" -c "$RESEARCH_DIR/$name" -n main
            tmux switch-client -t "$session"
          fi
        '';
      };
    in
    {
      packages = [
        cht
        sessionizer
        devSessionizer
        fileSessionizer
        researchSessionizer
      ];
      files.".config/tmux/tmux.conf" = ../files/tmux/tmux.conf;
    };
}
