{ inputs }:
let
  inherit (inputs.nixpkgs) lib;

  packages = lib.filter (file: baseNameOf file == "module.nix") (
    lib.filesystem.listFilesRecursive ../packages
  );
  names = map (file: baseNameOf (dirOf file)) packages;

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
          ../lifecycle/system/systemd.nix
          { programs.security-updates.enable = lib.mkDefault true; }
        ]
        ++ packages
        ++ modules;
      };
      inherit (evaluated) config;
      unsupported = lib.filterAttrs (
        _: platforms: !(builtins.elem config.platform platforms)
      ) config.supportedPlatforms;
      incompatible = lib.concatStringsSep ", " (builtins.attrNames unsupported);
    in
    if system != "x86_64-linux" then
      throw "Unsupported Workbench system: ${system}"
    else if unsupported != { } then
      throw "Unsupported on ${config.platform}: ${incompatible}"
    else
      import ./build.nix {
        inherit
          config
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
