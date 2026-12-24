{
  pkgs,
  settings,
  evaluate,
  platforms,
}:
let
  inherit (pkgs) lib;

  guest =
    { config, ... }:
    {
      config.programs = lib.mkMerge [
        # Enrolling a machine needs a real setup key.
        { netbird.profiles = lib.mkForce { }; }
        (lib.genAttrs config.testing.disabledPrograms (_: {
          enable = lib.mkForce false;
        }))
      ];
    };
  evaluated = evaluate (settings // { modules = settings.modules ++ [ guest ]; });
  inherit (evaluated.config) platform;
  image = (import ./images.nix { inherit pkgs platforms; }).${platform};
  generation = pkgs.linkFarm "workbench-vm" (
    { "guest.sh" = ./guest.sh; } // import ./bundle.nix { inherit pkgs evaluated; }
  );

  command =
    name: description: requirement:
    let
      runner = pkgs.writeShellApplication {
        name = "workbench-${name}";
        runtimeInputs = import ./tools.nix pkgs;
        text = ''
          ${builtins.readFile ../lifecycle/common.sh}
          ${builtins.readFile ./run.sh}
          (($# == 0)) || fail 'Usage: nix run .#${name}'
          [[ -f flake.nix ]] || fail 'Run from the configuration flake root.'
          ${requirement}
          vm_dir=${./.}
          run_vm ${name} online ${platform} ${generation} ${image}
        '';
      };
    in
    {
      type = "app";
      program = lib.getExe runner;
      meta.description = description;
    };
in
{
  test = command "test" "Install and check this configuration in a disposable Ubuntu VM" "";
  vm =
    command "vm" "Open a shell in a disposable Ubuntu VM"
      "[[ -t 0 ]] || fail 'Run this command in a terminal.'";
}
