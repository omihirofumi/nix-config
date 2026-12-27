{
  description = "System and user configurations for NixOS and macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      flake-parts,
      home-manager,
      nix-darwin,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      perSystem =
        { pkgs, system, ... }:
        let
          kakehashi = pkgs.callPackage ./pkgs/kakehashi.nix { };
          prpr = pkgs.callPackage ./pkgs/prpr.nix { };
          hx-ime = pkgs.callPackage ./pkgs/hx-ime { };
        in
        {
          formatter = pkgs.nixfmt;
          packages = {
            inherit kakehashi prpr hx-ime;
          }
          // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            hx-imed = pkgs.callPackage ./pkgs/hx-imed { };
          };
          devShells = import ./shells { inherit pkgs; };
        };

      flake = {
        nixosConfigurations.dev = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs self; };
          modules = [
            ./hosts/dev
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "hm-bak";
              home-manager.sharedModules = [ inputs.rex.homeManagerModules.default ];
              home-manager.extraSpecialArgs = { inherit inputs self; };
              home-manager.users.hirofumiomi = import ./home;
            }
          ];
        };

        darwinConfigurations.negi = nix-darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          specialArgs = { inherit inputs self; };
          modules = [
            ./hosts/negi
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "hm-bak";
              home-manager.sharedModules = [ inputs.rex.homeManagerModules.default ];
              home-manager.extraSpecialArgs = { inherit inputs self; };
              home-manager.users.hirofumiomi = import ./home;
            }
          ];
        };
      };
    };
}
