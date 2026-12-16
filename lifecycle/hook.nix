# Package a group's lifecycle.sh where the Workbench commands discover it in the profile.
{ pkgs }:
{
  name,
  script,
  runtimeInputs ? [ ],
  runtimeEnv ? { },
}:
let
  hook = pkgs.writeShellApplication {
    name = "workbench-${name}-lifecycle";
    bashOptions = [ ];
    inherit runtimeEnv;
    runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;

    text = ''
      ${builtins.readFile ./common.sh}
      ${builtins.readFile script}

      declare -F install update clean >/dev/null \
          || fail 'Define install(), update() and clean() in packages/${name}/lifecycle.sh.'

      case ''${1:-} in
          install) install ;;
          update) update ;;
          clean) clean ;;
          *) fail 'Expected install, update or clean.' ;;
      esac
    '';
  };
in
pkgs.linkFarm "workbench-${name}" {
  "share/workbench/lifecycle/${name}" = pkgs.lib.getExe hook;
}
