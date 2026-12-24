{
  pkgs,
  base,
  evaluate,
  testing,
}:
let
  inherit (pkgs) lib;
  build =
    {
      modules ? [ ],
      script ? null,
    }:
    let
      # Guests have no desktop keyring for the backup password.
      guest.programs.backup.enable = lib.mkForce false;
      result = evaluate (base // { modules = base.modules ++ [ guest ] ++ modules; });
      inherit (result.outputs) apps packages;
      version = lib.removePrefix "ubuntu-" result.config.platform;
      generation = pkgs.linkFarm "workbench-vm" (
        {
          "guest.sh" = ./guest.sh;
          initial = packages.default;
          "bin/apply" = apps.apply.program;
          "bin/check" = apps.check.program;
          "bin/uninstall" = apps.uninstall.program;
        }
        // lib.optionalAttrs (script != null) { "test.sh" = script; }
      );
      command =
        name: args:
        let
          runner = pkgs.writeShellApplication {
            name = "workbench-${name}";
            runtimeInputs = import ./tools.nix pkgs;
            text =
              builtins.readFile ../lifecycle/common.sh
              + builtins.readFile ./run.sh
              + ''
                [[ -f flake.nix ]] || fail 'Run from the configuration flake root.'
                vm_dir=${./.}
                ${args}
                run_vm "$mode" "$network" ${version} ${generation}
              '';
          };
        in
        {
          type = "app";
          program = lib.getExe runner;
          meta.description = "Workbench ${name} in a disposable Ubuntu VM";
        };
    in
    {
      test = command "test" ''
        mode=check network=offline
        if (( $# )); then
            [[ $# == 1 && $1 == --full ]] || fail 'Usage: nix run .#test [-- --full]'
            mode=full network=online
        fi
      '';
      vm = command "vm" ''
        (( $# == 0 )) || fail 'Usage: nix run .#vm'
        [[ -t 0 ]] || fail 'Run this command in a terminal.'
        mode=shell network=online
      '';
    };
in
build testing
