{
  config,
  lib,
  pkgs,
  system,
}:
let
  inherit (config) programs hooks;
  hookNames = builtins.attrNames hooks;
  validName = name: builtins.match "[a-zA-Z][a-zA-Z0-9_-]*" name != null;
  dependencies = lib.concatMap (name: hooks.${name}.after) hookNames;
  missing = lib.subtractLists hookNames dependencies;
  sorted = lib.toposort (a: b: builtins.elem a hooks.${b}.after) hookNames;
  needsSecrets =
    config.github.tokenId != null || lib.any (hook: hook.secrets != { }) (lib.attrValues hooks);

  order =
    if lib.any (file: file != null) (lib.attrValues config.projects) && !programs.git then
      throw "Enable programs.git for project Git configurations"
    else if !lib.all validName hookNames then
      throw "Invalid Workbench hook name"
    else if missing != [ ] then
      throw "Missing hooks: ${lib.concatStringsSep ", " missing}"
    else if sorted ? cycle then
      throw "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}"
    else if config.github.tokenId != null && !programs.github then
      throw "Enable programs.github to use github.tokenId"
    else if config.netbird.setupKeyId != null && !programs.netbird then
      throw "Enable programs.netbird to use netbird.setupKeyId"
    else if needsSecrets && !programs.secrets then
      throw "Enable programs.secrets for BWS authentication"
    else
      sorted.result;

  dotfiles = lib.filterAttrs (_: path: path != null) config.dotfiles;
  defaults = lib.filterAttrs (
    name: path:
    validName name
    && path == "packages/${name}/dotfiles"
    && builtins.pathExists (../packages + "/${name}/dotfiles")
  ) dotfiles;
  writeList = name: entries: pkgs.writeText name (lib.concatMapStrings (item: "${item}\n") entries);
  manifest = pkgs.linkFarm "workbench-manifest" (
    {
      "share/workbench/order" = writeList "order" order;
      "share/workbench/projects" = writeList "projects" (builtins.attrNames config.projects);
      "share/workbench/dotfiles" = writeList "dotfiles" (lib.attrValues dotfiles);
    }
    // lib.mapAttrs' (
      _: path: lib.nameValuePair "share/workbench/defaults/${path}" (../. + "/${path}")
    ) defaults
  );

  lifecycleHook = import ../lifecycle/hook.nix { inherit pkgs; };
  bundle = pkgs.buildEnv {
    name = "workbench";
    paths =
      config.packages
      ++ [ manifest ]
      ++ map (name: lifecycleHook (hooks.${name} // { inherit name; })) order;
    pathsToLink = [
      "/bin"
      "/share"
    ];
    extraOutputsToInstall = [ "man" ];
  };

  commands = import ../lifecycle {
    inherit pkgs;
    hostSetup = import ../platforms {
      inherit lib;
      inherit (config) ubuntu;
    };
  };
in
{
  inherit config order dotfiles;
  outputs = {
    packages.${system}.default = bundle;
    apps.${system} =
      lib.mapAttrs (action: program: {
        type = "app";
        meta.description = "Workbench " + action;
        program = lib.getExe program;
      }) commands
      // lib.optionalAttrs programs.secrets {
        secret = {
          type = "app";
          meta.description = "Read a BWS secret or provision the keyring";
          program = "${bundle}/bin/workbench-secret";
        };
      };
    checks.${system} = commands;
  };
}
