{
  config,
  dotfiles,
  hooks,
  pkgs,
}:
let
  inherit (pkgs) lib;
  inherit (config) apt systemd;
  units = builtins.attrNames systemd.user.units;
  enabled = builtins.attrNames (lib.filterAttrs (_: target: target != null) systemd.user.units);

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
    order=(${lib.escapeShellArgs hooks.order})
    reverse_order=(${lib.escapeShellArgs (lib.reverseList hooks.order)})
    ${builtins.readFile ./hooks.sh}
    run_hooks "$@"
  '';

  checkRepo = name: repo: "check_repo ${name} ${repo.key} ${lib.escapeShellArg repo.source}";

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
        ${builtins.readFile ./system/apt.sh}
        ${builtins.readFile ./system/systemd.sh}

        ${lib.toShellVars {
          inherit units;
          hook_names = hooks.order;
          inherit (config) directories groups platform;
          inherit (apt) packages conflicts;
          sources = lib.attrValues dotfiles;
          snaps = config.snap.packages;
          system_units = systemd.system.units;
          enabled_units = enabled;
        }}

        preflight() {
            :
            ${lib.concatMapAttrsStringSep "\n" checkRepo apt.repositories}
            ${config.preflight}
        }

        post_apt() {
            :
            ${config.postApt}
        }

        ${builtins.readFile ./generation.sh}
      '';

in
{
  commands = lib.genAttrs [ "install" "update" "uninstall" ] entry;
  generation = pkgs.linkFarm "workbench-generation" (
    hooks.files
    // {
      "share/workbench/generation" = lib.getExe generation;
      "share/workbench/hooks" = lib.getExe runHooks;
    }
  );
}
