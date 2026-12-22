{
  config,
  dotfiles,
  hooks,
  pkgs,
}:
let
  inherit (pkgs) lib;

  command =
    name: runtimeInputs: text:
    pkgs.writeShellApplication {
      name = "workbench-${name}";
      bashOptions = [ ];
      runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;
      text = builtins.readFile ./common.sh + text;
    };

  entry =
    action:
    command action [ pkgs.util-linux pkgs.git ] ''
      action=${action}
      ${builtins.readFile ./workbench.sh}
    '';

  runHooks = command "hooks" [ ] ''
    order=(${lib.escapeShellArgs config.hookOrder})
    reverse_order=(${lib.escapeShellArgs (lib.reverseList hooks.order)})
    ${builtins.readFile ./hooks.sh}
    run_hooks "$@"
  '';

  generation =
    command "generation"
      (with pkgs; [
        diffutils
        findutils
        gnugrep
        stow
      ])
      ''
        ${builtins.readFile ./dotfiles.sh}
        ${builtins.readFile ./preflight.sh}
        ${config.systemScript}

        ${lib.toShellVars {
          hook_names = hooks.order;
          inherit (config) directories;
          sources = lib.attrValues dotfiles;
          layers = lib.unique (
            map (
              path:
              builtins.path {
                inherit path;
                name = "overrides";
              }
            ) config.overrides
          );
        }}

        ${builtins.readFile ./generation.sh}
      '';

in
{
  commands = lib.genAttrs [ "apply" "check" "uninstall" ] entry;
  generation = pkgs.linkFarm "workbench-generation" (
    hooks.files
    // {
      "share/workbench/generation" = lib.getExe generation;
      "share/workbench/hooks" = lib.getExe runHooks;
    }
  );
}
