{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config.lifecycle) checks files script;

  command =
    action:
    utils.program {
      name = "workbench-${action}";
      runtimeInputs = with pkgs; [
        git
        util-linux
      ];
      text = ''
        action=${action}
        ${builtins.readFile ./workbench.sh}
      '';
    };

  # The commands run this program of the generation that they install or remove.
  generation = utils.program {
    name = "workbench-generation";
    runtimeInputs = with pkgs; [
      diffutils
      findutils
      gnugrep
      stow
    ];
    text = ''
      ${script}

      # Report every conflict instead of stopping at the first.
      run_checks() {
          local failed=0
          ${lib.concatMapStringsSep "\n" (check: "(${check}) || failed=1") checks}
          return "$failed"
      }

      ${builtins.readFile ./generation.sh}
    '';
  };
in
{
  options.lifecycle = {
    script = mkOption {
      type = types.lines;
      internal = true;
      description = "Bash functions and variables for the steps of a generation.";
    };
    checks = mkOption {
      type = types.listOf types.str;
      internal = true;
      description = "Commands that fail when apply cannot install the generation in $next.";
    };
    files = mkOption {
      type = types.attrsOf types.pathInStore;
      internal = true;
      description = "Files of a generation under share/workbench.";
    };
    generation = mkOption {
      type = types.package;
      internal = true;
      readOnly = true;
      description = "Everything that apply needs besides the packages.";
    };
  };

  config = {
    commands = lib.genAttrs [ "apply" "check" "healthcheck" "uninstall" ] command;
    lifecycle = {
      files.generation = lib.getExe generation;
      generation = pkgs.linkFarm "workbench-generation" (
        lib.mapAttrs' (name: lib.nameValuePair "share/workbench/${name}") files
      );
    };
  };
}
