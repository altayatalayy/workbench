{ inputs }:
let
  inherit (inputs.nixpkgs) lib;

  platforms = import ./platforms.nix { inherit lib; };
  eachSystem = lib.genAttrs (builtins.attrNames platforms.systems);

  packages = lib.filter (file: baseNameOf file == "module.nix") (
    lib.filesystem.listFilesRecursive ../packages
  );
  names = map (file: baseNameOf (dirOf file)) packages;

  modules = lib.genAttrs names (name: {
    _file = "workbench/${name}";
    programs.${name}.enable = lib.mkDefault true;
  });

  evaluate =
    system:
    { modules }:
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
            platforms
            names
            secrets
            ;
          platform = platforms.releases.${evaluated.config.platform};
          fragments = import ./fragments.nix { inherit lib pkgs; };
        };
        modules = [
          ./options.nix
          ../lifecycle/system
          { programs.security-updates.enable = lib.mkDefault true; }
        ]
        ++ packages
        ++ modules;
      };
      inherit (evaluated) config;
      incompatible =
        target: rules:
        builtins.attrNames (lib.filterAttrs (_: allowed: !(builtins.elem target allowed)) rules);
      unsupported = lib.unique (
        incompatible config.platform config.supportedPlatforms
        ++ incompatible system config.supportedSystems
      );
    in
    if !(builtins.hasAttr system platforms.systems) then
      throw "Unsupported Workbench system: ${system}"
    else if config.errors != [ ] then
      throw (lib.concatLines config.errors)
    else if unsupported != [ ] then
      throw "${config.platform} (${system}) excludes: ${lib.concatStringsSep ", " unsupported}"
    else
      import ./build.nix {
        inherit
          config
          lib
          pkgs
          secrets
          ;
      };
in
{
  inherit modules;
  profiles = import ../profiles { inherit modules; };
  lib.mkWorkbench =
    { modules }:
    let
      outputs = eachSystem (system: (evaluate system { inherit modules; }).outputs);
    in
    {
      apps = eachSystem (system: outputs.${system}.apps);
      packages = eachSystem (system: outputs.${system}.packages);
      checks = eachSystem (system: outputs.${system}.checks);
    };
  inherit eachSystem evaluate platforms;
}
