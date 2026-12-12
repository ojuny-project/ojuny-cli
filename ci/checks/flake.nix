{
  description = "ojuny-cli checks CI target";

  inputs.target.url = "path:../..";
  inputs.nixpkgs.follows = "target/nixpkgs";

  outputs =
    { self, target, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      mkFull =
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          lib = pkgs.lib;
          binaryInfo =
            if builtins.pathExists ../../binary-url.json then
              builtins.fromJSON (builtins.readFile ../../binary-url.json)
            else
              null;
          checks =
            (target.checks.${system} or { })
            // import ../../tests/light-nix/checks.nix {
              self = target;
              inherit pkgs binaryInfo;
              source = lib.cleanSource ../..;
            };
        in
        pkgs.linkFarm "ojuny-cli-checks-full-${system}" (
          lib.mapAttrsToList (name: check: { inherit name; path = check; }) checks
        );
    in
    {
      hydraJobs = builtins.listToAttrs (
        map (system: {
          name = system;
          value = { full = mkFull system; };
        }) systems
      );
    };
}
