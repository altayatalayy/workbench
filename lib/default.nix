{ inputs }:
let
  inherit (inputs.nixpkgs) lib;

  # Stop at a package boundary so dotfiles never become modules.
  discover =
    dir:
    if builtins.pathExists (dir + "/default.nix") then
      [ dir ]
    else
      lib.concatMap discover (
        lib.mapAttrsToList (name: _: dir + "/${name}") (
          lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir)
        )
      );

  packages = discover ../packages;
  names = map baseNameOf packages;

  modules = lib.genAttrs names (name: {
    _file = "workbench/${name}";
    programs.${name}.enable = lib.mkDefault true;
  });

  evaluate =
    {
      modules,
      system ? "x86_64-linux",
    }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      secrets = import ./secrets.nix {
        inherit pkgs lib;
        providers = evaluated.config.secretProviders;
      };
      evaluated = lib.evalModules {
        specialArgs = {
          inherit
            inputs
            pkgs
            names
            secrets
            ;
          fragments = import ./fragments.nix { inherit lib pkgs; };
        };
        modules = [
          ./options.nix
        ]
        ++ packages
        ++ modules;
      };
    in
    import ./build.nix {
      inherit (evaluated) config;
      inherit
        lib
        pkgs
        system
        secrets
        ;
    };
in
{
  inherit modules;
  profiles = import ../profiles { inherit modules; };
  lib.mkWorkbench = args: (evaluate args).outputs;
  inherit evaluate;
}
