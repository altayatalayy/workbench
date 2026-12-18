{ lib, profiles }:
let
  # Children sort after their parents. Match them first.
  paths = lib.reverseList (builtins.attrNames profiles);
  match = path: ''
    "$home/${path}/"*) profile=${lib.escapeShellArg profiles.${path}} ;;
  '';
in
lib.optionalString (paths != [ ]) ''
  home=$(cd -P -- "$HOME" && pwd -P) || exit 1
  directory=$(pwd -P) || exit 1
  case "$directory/" in
      ${lib.concatMapStrings match paths}
  esac
''
