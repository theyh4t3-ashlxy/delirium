{
  description = "nixos system configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix/v2.41.1-6030960702128128";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, lanzaboote, antigravity-nix, impermanence, ... }@inputs: {
    nixosConfigurations = {
      # architecture comes from hardware-configuration.nix instead of the deprecated system arg
      lost = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          lanzaboote.nixosModules.lanzaboote
          impermanence.nixosModules.impermanence
          ./nixos/configuration.nix
        ];
      };

      # nixos-rebuild --flake . matches the active hostname (lost); default is handy for .#default from an iso
      default = self.nixosConfigurations.lost;
    };
  };
}
