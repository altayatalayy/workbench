{ pkgs, auth }:
{
  name,
  script ? null,
  text ? builtins.readFile script,
  runtimeInputs,
  runtimeEnv,
  secrets,
  ...
}:
let
  inherit (pkgs) lib;
  hook = pkgs.writeShellApplication {
    name = "workbench-${name}-lifecycle";
    bashOptions = [ ];
    inherit runtimeEnv;
    runtimeInputs = [
      pkgs.coreutils
    ]
    ++ runtimeInputs
    ++ lib.optionals (secrets != { }) auth.runtimeInputs;

    text = ''
      ${builtins.readFile ./common.sh}
      unset BWS_ACCESS_TOKEN
      ${text}

      case ''${1:-} in
          install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
          update | clean) declare -F "$1" >/dev/null || exit 0 ;;
          *) fail 'Expected install, update or clean.' ;;
      esac

      ${lib.optionalString (secrets != { }) ''
        if [[ $1 != clean ]]; then
            ${auth.functions}
            ${lib.concatStrings (lib.mapAttrsToList auth.load secrets)}
        fi
      ''}
      "$1"
    '';
  };
in
pkgs.linkFarm "workbench-${name}" {
  "share/workbench/lifecycle/${name}" = pkgs.lib.getExe hook;
}
