{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  options = {
    dotfiles = utils.omittable "Directories that mirror the home directory. Null omits a group." (
      types.either types.path types.package
    );

    overrides = mkOption {
      type = types.listOf types.path;
      default = [ ];
      description = "Override directories in increasing priority, before the active checkout.";
    };

    directories = utils.list "Directories to create and to preserve on uninstall." utils.homePath;
  };

  config.lifecycle = {
    script = builtins.readFile ./dotfiles.sh;
    checks = [ ''check_dotfiles "$next/share/workbench/dotfiles"'' ];

    # Merge the groups of all modules and the imported overrides into one Stow package.
    files.dotfiles = pkgs.runCommand "workbench-dotfiles" { } ''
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
      '') config.dotfiles}
      ${lib.concatMapStrings (source: ''
        merge --remove-destination ${source}
      '') config.overrides}

      cd "$out"
      mkdir --parents -- . ${lib.escapeShellArgs config.directories}
    '';
  };
}
