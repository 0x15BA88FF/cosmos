{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      disko,
      agenix,
      nixpkgs,
      ...
    }:
    let
      lib = nixpkgs.lib;
      mkFeature = import ./lib/mk-feature.nix;

      hostNames = lib.attrNames (
        lib.filterAttrs (n: t: t == "directory" && !(lib.hasPrefix "_" n)) (builtins.readDir ./hosts)
      );

      mkHost =
        name:
        lib.nixosSystem {
          specialArgs = { inherit inputs mkFeature; };
          modules = [
            inputs.disko.nixosModules.disko
            inputs.agenix.nixosModules.default

            {
              nixpkgs = {
                overlays = import ./overlays;
                config.allowUnfree = true;
              };
            }

            { networking.hostName = name; }
            ./hosts/${name}
            ./modules
          ];
        };
    in
    {
      nixosConfigurations = lib.genAttrs hostNames mkHost;
    };
}
