{
  config,
  dotfiles,
  hooks,
  pkgs,
}:
let
  inherit (pkgs) lib;
  inherit (config.secretScripts) automatic;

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
    reverse_order=(${lib.escapeShellArgs (lib.reverseList config.hookOrder)})
    ${builtins.readFile ./hooks.sh}
    run_hooks "$@"
  '';

  # Scripts keep the strict mode of writeShellApplication, so any failing command fails the check.
  healthchecks = lib.mapAttrs (
    name: check:
    lib.getExe (
      pkgs.writeShellApplication {
        name = "healthcheck-${name}";
        inherit (check) runtimeInputs;
        text = builtins.readFile ./common.sh + check.script;
      }
    )
  ) (lib.filterAttrs (_: check: check != null) config.healthchecks);

  runHealthchecks =
    let
      userUnits = lib.partition (name: config.systemd.user.units.${name} != null) (
        builtins.attrNames config.systemd.user.units
      );
      systemFileUnits = map baseNameOf (
        builtins.attrNames (lib.filterAttrs (_: file: file.activation != null) config.systemFiles)
      );
    in
    command "healthcheck" [ ] ''
      ${lib.toShellVars {
        system_units = config.systemd.system.units;
        user_units = userUnits.right;
        idle_system_units = systemFileUnits;
        idle_user_units = userUnits.wrong;
        names = builtins.attrNames healthchecks;
        inherit healthchecks;
      }}
      ${builtins.readFile ./healthcheck.sh}
    '';

  # Ask for missing secrets.
  provision = command "secrets" [ ] ''
    ${automatic}
    ensure_secrets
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
        ${builtins.readFile ./checks.sh}
        ${config.systemScript}

        ${lib.toShellVar "hook_names" config.hookOrder}
        ${builtins.readFile ./generation.sh}
      '';

in
{
  commands = lib.genAttrs [ "apply" "check" "healthcheck" "uninstall" ] entry;
  generation = pkgs.linkFarm "workbench-generation" (
    hooks.files
    // {
      "share/workbench/dotfiles" = import ./dotfiles.nix {
        inherit pkgs;
        inherit (config) directories overrides;
        groups = dotfiles;
      };
      "share/workbench/generation" = lib.getExe generation;
      "share/workbench/healthcheck" = lib.getExe runHealthchecks;
      "share/workbench/hooks" = lib.getExe runHooks;
    }
    // lib.optionalAttrs (automatic != "") {
      "share/workbench/secrets" = lib.getExe provision;
    }
  );
}
