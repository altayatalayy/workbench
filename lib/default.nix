{ inputs }:
let
  inherit (inputs.nixpkgs) lib;

  platforms = import ./platforms.nix { inherit lib; };
  eachSystem = lib.genAttrs (builtins.attrNames platforms.systems);

  discoverPackages =
    directory:
    let
      files = lib.filesystem.listFilesRecursive directory;
      imports = lib.filter (file: baseNameOf file == "module.nix") files;
      names = map (file: baseNameOf (dirOf file)) imports;
    in
    {
      inherit imports;
      options.programs = lib.genAttrs names (name: {
        enable = lib.mkEnableOption name;
      });
    };

  core = discoverPackages ../packages;

  modules = lib.mapAttrs (name: _: {
    _file = "workbench/${name}";
    programs.${name}.enable = lib.mkDefault true;
  }) core.options.programs;

  evaluate =
    system:
    {
      modules,
      dependencies ? { },
    }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      evaluated = lib.evalModules {
        specialArgs = {
          inherit
            inputs
            pkgs
            platforms
            dependencies
            ;
          platform = platforms.releases.${evaluated.config.platform};
          fragments = import ./fragments.nix { inherit lib pkgs; };
        };
        modules = [
          core
          ./options.nix
          ../lifecycle/system
          ../lifecycle/secrets
          {
            programs.backup.enable = lib.mkDefault true;
            programs.security-updates.enable = lib.mkDefault true;
          }
        ]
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
      import ./build.nix { inherit config lib pkgs; };
in
{
  inherit modules;
  profiles = import ../profiles { inherit modules; };
  lib.discoverPackages = discoverPackages;
  lib.mkWorkbench =
    settings:
    let
      base = removeAttrs settings [ "testing" ];
      outputs = eachSystem (system: (evaluate system base).outputs);
      vm =
        system:
        import ../vm {
          inherit base;
          evaluate = evaluate system;
          pkgs = inputs.nixpkgs.legacyPackages.${system};
          testing = settings.testing or { };
        };
    in
    {
      apps = eachSystem (system: outputs.${system}.apps // vm system);
      packages = eachSystem (system: outputs.${system}.packages);
      checks = eachSystem (system: outputs.${system}.checks);
    };
  inherit eachSystem evaluate platforms;
}
