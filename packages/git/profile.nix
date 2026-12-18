{ lib, directories }:
let
  mapped = lib.filterAttrs (_: entry: entry.profile != null) directories;
  # Children sort after their parents. Match them first.
  paths = lib.reverseList (builtins.attrNames mapped);
  match = path: ''
    "$home/${path}/"*) profile=${mapped.${path}.profile} ;;
  '';
in
lib.optionalString (paths != [ ]) ''
  home=$(cd -P -- "$HOME" && pwd -P) || exit 1
  directory=$(pwd -P) || exit 1
  case "$directory/" in
      ${lib.concatMapStrings match paths}
  esac
''
