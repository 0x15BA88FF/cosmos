{ mkFeature, ... }@args: mkFeature args {
  name = "git";
  system = { pkgs, ... }: {
    environment.etc = {
      "gitconfig".text = ''
        [core]
          hooksPath = /etc/git/hooks
      '';
      "git/hooks/pre-commit".source = "${
        pkgs.writeShellApplication {
          name = "pre-commit";
          runtimeInputs = [ pkgs.gitleaks ];
          text = ''
            if ! gitleaks protect --no-banner --staged --verbose; then
              echo "Found potential secrets. Review or use 'git commit --no-verify'"
              exit 1
            fi
          '';
        }
      }/bin/pre-commit";
    };
  };
  user = { pkgs, ... }: {
    packages = [ pkgs.git ];
    files.".config/git/config" = ../files/git/config;
  };
}
