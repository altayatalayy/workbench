{ config, pkgs }:
let
  inherit (pkgs) lib;
  inherit (config.secretScripts) automatic provision;
  common = builtins.readFile ./common.sh;

  provisioning = lib.optionalAttrs (automatic != "") {
    secrets = {
      script = ''
        ${automatic}
        install() { ensure_secrets; }
        update() { ensure_secrets; }
      '';
      runtimeInputs = [ ];
    };
  };
  hooks = config.hooks // provisioning;
  order = builtins.attrNames provisioning ++ config.hookOrder;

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
          load_secrets() {
              [[ $action != clean ]] || fail 'Cannot load secrets during cleanup.'
              ${profile.secrets}
          }

          action=$1
          ${script}

          case ''${1:-} in
              install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
              update | clean) declare -F "$1" >/dev/null || exit 0 ;;
              *) fail 'Expected install, update or clean.' ;;
          esac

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
