{
  config,
  pkgs,
  auth,
}:
let
  inherit (pkgs) lib;
  hookList = lib.attrValues config.hooks;
  references = config.runtimeSecrets ++ lib.concatMap (hook: lib.attrValues hook.secrets) hookList;
  provision = auth.provision references;
  consumers = lib.mapAttrs (
    _: hook:
    hook
    // {
      after = hook.after ++ auth.dependencies (lib.attrValues hook.secrets);
    }
  ) config.hooks;
  hooks = consumers // provision.hooks;

  hookNames = builtins.attrNames hooks;
  validName = name: builtins.match "[a-zA-Z][a-zA-Z0-9_-]*" name != null;
  dependencies = lib.concatMap (name: hooks.${name}.after) hookNames;
  missing = lib.subtractLists hookNames dependencies;
  sorted = lib.toposort (a: b: builtins.elem a hooks.${b}.after) hookNames;

  order =
    if config.errors != [ ] then
      throw (lib.concatLines config.errors)
    else if lib.intersectAttrs consumers provision.hooks != { } then
      throw "A hook name conflicts with a secret provider"
    else if !lib.all validName hookNames then
      throw "Invalid Workbench hook name"
    else if missing != [ ] then
      throw "Missing hooks: ${lib.concatStringsSep ", " missing}"
    else if sorted ? cycle then
      throw "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}"
    else
      builtins.deepSeq [ config.directories references ] sorted.result;

  executable =
    name:
    {
      script,
      runtimeInputs,
      runtimeEnv,
      secrets,
      ...
    }:
    let
      runtime = auth.runtime (lib.attrValues secrets);
    in
    lib.getExe (
      pkgs.writeShellApplication {
        name = "workbench-${name}-lifecycle";
        bashOptions = [ ];
        inherit runtimeEnv;
        runtimeInputs = [
          pkgs.coreutils
        ]
        ++ runtimeInputs
        ++ runtime.runtimeInputs;

        text = ''
          ${builtins.readFile ./common.sh}
          ${script}

          case ''${1:-} in
              install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
              update | clean) declare -F "$1" >/dev/null || exit 0 ;;
              *) fail 'Expected install, update or clean.' ;;
          esac

          ${lib.optionalString (secrets != { }) ''
            if [[ $1 != clean ]]; then
                ${runtime.functions}
                ${lib.concatMapAttrsStringSep "" auth.load secrets}
            fi
          ''}
          "$1"
        '';
      }
    );
in
{
  inherit order;
  files = lib.genAttrs' order (
    name: lib.nameValuePair "share/workbench/lifecycle/${name}" (executable name hooks.${name})
  );
  commands = lib.optionalAttrs (references != [ ]) { secret = provision.app; };
}
