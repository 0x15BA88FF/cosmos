{ mkFeature, ... }@args: mkFeature args {
  name = "ssh";
  system = _: {
    programs.ssh = {
      startAgent = true;
      extraConfig = ''
        Host *
          IdentityFile ~/.ssh/id_ed25519
          AddKeysToAgent yes
      '';
    };
  };
}
