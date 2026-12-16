{
  description = "Revolut X command-line tools, MCP server, Node.js client and agent skills";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
    }:
    let
      forSystems = nixpkgs.lib.genAttrs [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
    in
    {
      packages = forSystems (system: import ./nix/packages.nix nixpkgs.legacyPackages.${system});

      homeManagerModules.default = import ./nix/home-manager.nix self;

      checks = forSystems (
        system:
        import ./nix/checks.nix {
          inherit home-manager;
          pkgs = nixpkgs.legacyPackages.${system};
          packages = self.packages.${system};
          module = self.homeManagerModules.default;
        }
      );
    };
}
