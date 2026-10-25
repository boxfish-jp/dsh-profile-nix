{
  description = "DSH launcher with Nix-built profiles, declarative plugins, and skills";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      mkDsh =
        {
          pkgs,
          dsh,
          webPort ? 8080,
          skills ? [ ],
          plugins ? [ ],
          profiles ? {
            web = { };
          },
          pnpm ? pkgs.pnpm,
        }:
        let
          skillsArtifacts = import ./lib/skills.nix { inherit pkgs skills; };
          profileArtifacts = import ./lib/profiles.nix {
            inherit
              pkgs
              dsh
              pnpm
              plugins
              profiles
              ;
            skillsBundle = skillsArtifacts.bundle;
          };
          package = import ./lib/launcher.nix {
            inherit
              pkgs
              dsh
              webPort
              ;
            profiles = profileArtifacts;
          };
        in
        package
        // {
          passthru = (package.passthru or { }) // {
            profiles = profileArtifacts;
          };
        };
    in
    {
      lib.mkDsh = mkDsh;
      lib.mkDshIntegrationCheck = args: import ./tests/integration.nix (args // { inherit mkDsh; });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      checks = forAllSystems (
        pkgs:
        import ./tests/checks.nix {
          inherit pkgs;
          inherit (self.lib) mkDsh;
        }
      );
    };
}
