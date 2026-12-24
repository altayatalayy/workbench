# Merge the dotfile groups of all modules and the imported overrides into one Stow package.
{
  pkgs,
  groups,
  overrides,
  directories,
}:
let
  inherit (pkgs) lib;
in
pkgs.runCommand "workbench-dotfiles" { } ''
  # Stow rejects absolute links, so copy the files that they lead to.
  merge() {
      cp --recursive --dereference "$1" "$2/." "$out" || return 1
      # The next source can add files to the same directories.
      chmod --recursive u+w "$out"
  }

  mkdir "$out"
  ${lib.concatMapAttrsStringSep "\n" (name: source: ''
    if ! merge --update=none-fail ${source}; then
        echo 'error: dotfiles.${name} conflicts with a file of another module.' >&2
        exit 1
    fi
  '') groups}
  ${lib.concatMapStrings (source: ''
    merge --remove-destination ${source}
  '') overrides}

  cd "$out"
  mkdir --parents -- . ${lib.escapeShellArgs directories}
''
