{
  config,
  lib,
  pkgs,
  system,
  secrets,
}:
let
  hookList = lib.attrValues config.hooks;
  references = config.runtimeSecrets ++ lib.concatMap (hook: lib.attrValues hook.secrets) hookList;
  accounts = lib.groupBy (ref: ref.account) references;
  provision = import ../packages/bws/provision.nix { inherit pkgs secrets accounts; };
  hooks =
    lib.mapAttrs (
      _: hook:
      hook
      // {
        after = hook.after ++ lib.optional (hook.secrets != { }) "bws";
      }
    ) config.hooks
    // lib.optionalAttrs (accounts != { }) { bws = provision.hook; };

  hookNames = builtins.attrNames hooks;
  validName = name: builtins.match "[a-zA-Z][a-zA-Z0-9_-]*" name != null;
  dependencies = lib.concatMap (name: hooks.${name}.after) hookNames;
  missing = lib.subtractLists hookNames dependencies;
  sorted = lib.toposort (a: b: builtins.elem a hooks.${b}.after) hookNames;

  order =
    if config.errors != [ ] then
      throw (lib.concatLines config.errors)
    else if config.hooks ? bws then
      throw "The bws hook name is reserved"
    else if !lib.all validName hookNames then
      throw "Invalid Workbench hook name"
    else if missing != [ ] then
      throw "Missing hooks: ${lib.concatStringsSep ", " missing}"
    else if sorted ? cycle then
      throw "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}"
    else
      builtins.deepSeq [ config.projects references ] sorted.result;

  dotfiles = lib.filterAttrs (_: path: path != null) config.dotfiles;
  writeList = name: entries: pkgs.writeText name (lib.concatLines (map (item: "${item}") entries));
  manifest = pkgs.linkFarm "workbench-manifest" {
    "share/workbench/host.sh" = pkgs.writeText "host.sh" (
      import ../platforms {
        inherit lib;
        inherit (config) ubuntu;
      }
    );
    "share/workbench/order" = writeList "order" order;
    "share/workbench/directories" = writeList "directories" (builtins.attrNames config.projects);
    "share/workbench/dotfiles" = writeList "dotfiles" (lib.attrValues dotfiles);
  };

  lifecycleHook = import ../lifecycle/hook.nix {
    inherit pkgs;
    auth = secrets;
  };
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

  commands =
    import ../lifecycle { inherit pkgs; }
    // lib.optionalAttrs (accounts != { }) { secret = provision.app; };
in
{
  inherit config order dotfiles;
  outputs = {
    packages.${system}.default = bundle;
    apps.${system} = lib.mapAttrs (action: program: {
      type = "app";
      meta.description = "Workbench " + action;
      program = lib.getExe program;
    }) commands;
    checks.${system} = commands;
  };
}
