{ config, pkgs }:
let
  inherit (pkgs) lib;
  inherit (config.secretScripts) provision;
  common = builtins.readFile ./common.sh;

  # Hooks that read secrets run after the hook that provisions them.
  consumers = lib.mapAttrs (
    _: hook:
    hook
    // {
      after = hook.after ++ lib.optional (hook.profiles.default.secrets != { }) "secrets";
    }
  ) config.hooks;
  provisioning = lib.optionalAttrs (provision != "") {
    secrets = {
      script = ''
        ${provision}
        install() { ensure_secrets; }
        update() { ensure_secrets; }
      '';
      runtimeInputs = [ ];
      after = [ ];
    };
  };
  hooks = consumers // provisioning;

  hookNames = builtins.attrNames hooks;
  validName = name: builtins.match "[a-zA-Z][a-zA-Z0-9_-]*" name != null;
  dependencies = lib.concatMap (name: hooks.${name}.after) hookNames;
  missing = lib.subtractLists hookNames dependencies;
  sorted = lib.toposort (a: b: builtins.elem a hooks.${b}.after) hookNames;

  order =
    if !lib.all validName hookNames then
      throw "Invalid Workbench hook name"
    else if missing != [ ] then
      throw "Missing hooks: ${lib.concatStringsSep ", " missing}"
    else if sorted ? cycle then
      throw "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}"
    else
      sorted.result;

  executable =
    name:
    { script, runtimeInputs, ... }:
    let
      # Plain values reach every action. Clean never reads secrets.
      profile =
        config.secretScripts.hooks.${name} or {
          environment = "";
          secrets = "";
        };
    in
    lib.getExe (
      pkgs.writeShellApplication {
        name = "workbench-${name}-lifecycle";
        bashOptions = [ ];
        runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;

        text = ''
          ${common}
          ${profile.environment}
          ${script}

          case ''${1:-} in
              install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
              update | clean) declare -F "$1" >/dev/null || exit 0 ;;
              *) fail 'Expected install, update or clean.' ;;
          esac

          ${lib.optionalString (profile.secrets != "") ''
            if [[ $1 != clean ]]; then
                ${profile.secrets}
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
  commands = lib.optionalAttrs (provision != "") {
    secret = pkgs.writeShellApplication {
      name = "secret";
      bashOptions = [ ];
      text = ''
        ${common}
        ${provision}
        [[ $# == 2 && $1 == provision ]] || fail 'Usage: nix run .#secret -- provision NAME'
        provision_secret "$2"
      '';
    };
  };
}
