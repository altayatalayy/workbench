{ config, pkgs }:
let
  inherit (pkgs) lib;
  inherit (config.secretScripts) provision;
  common = builtins.readFile ./common.sh;

  executable =
    name:
    { script, runtimeInputs, ... }:
    let
      # Plain values reach every action. Only install reads secrets.
      profile = config.secretScripts.hooks.${name};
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
              [[ $action == install ]] || fail 'Load secrets only in install().'
              ${profile.secrets}
          }

          action=$1
          ${script}

          case ''${1:-} in
              install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
              check_clean | clean) declare -F "$1" >/dev/null || exit 0 ;;
              *) fail 'Expected install, check_clean or clean.' ;;
          esac

          "$1"
        '';
      }
    );
in
{
  scripts = lib.mapAttrs executable config.hooks;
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
