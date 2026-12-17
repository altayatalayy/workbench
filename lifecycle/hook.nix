{ pkgs }:
{
  name,
  script,
  runtimeInputs,
  runtimeEnv,
  secrets,
  ...
}:
let
  inherit (pkgs) lib;
  loadSecret =
    key: id:
    if builtins.match "[A-Z][A-Z0-9_]*" key == null || key == "BWS_ACCESS_TOKEN" then
      throw "Invalid secret variable ${key} in ${name}"
    else
      ''
        ${key}=$(BWS_ACCESS_TOKEN="$BWS_ACCESS_TOKEN" "$WORKBENCH/bin/workbench-secret" \
            ${id}) || exit 1
        export ${key}
      '';

  hook = pkgs.writeShellApplication {
    name = "workbench-${name}-lifecycle";
    bashOptions = [ ];
    inherit runtimeEnv;
    runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;

    text = ''
      ${builtins.readFile ./common.sh}
      export -n BWS_ACCESS_TOKEN
      ${builtins.readFile script}

      case ''${1:-} in
          install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
          update | clean) declare -F "$1" >/dev/null || exit 0 ;;
          *) fail 'Expected install, update or clean.' ;;
      esac

      ${lib.optionalString (secrets != { }) ''
        if [[ $1 != clean ]]; then
            ${lib.concatStrings (lib.mapAttrsToList loadSecret secrets)}
        fi
      ''}
      unset BWS_ACCESS_TOKEN
      "$1"
    '';
  };
in
pkgs.linkFarm "workbench-${name}" {
  "share/workbench/lifecycle/${name}" = pkgs.lib.getExe hook;
}
