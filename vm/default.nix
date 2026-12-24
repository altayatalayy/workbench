{
  pkgs,
  settings,
  evaluate,
  platforms,
}:
let
  inherit (pkgs) lib;
  utils = import ../lib/utils.nix { inherit lib pkgs; };

  guest =
    { config, ... }:
    {
      config.programs = lib.mkMerge [
        # A VM has no logins to enroll a machine or to clone private repositories.
        {
          netbird.profiles = lib.mkForce { };
          repositories.bare = lib.mkForce { };
        }
        (lib.genAttrs config.testing.disabledPrograms (_: {
          enable = lib.mkForce false;
        }))
      ];
    };
  config = evaluate (settings // { modules = settings.modules ++ [ guest ]; });
  inherit (config) platform;
  image = (import ./images.nix { inherit pkgs platforms; }).${platform};
  generation = pkgs.linkFarm "workbench-vm" (
    { "guest.sh" = ./guest.sh; } // import ./bundle.nix { inherit config pkgs; }
  );

  command =
    name: description: requirement:
    let
      runner = utils.program {
        name = "workbench-${name}";
        runtimeInputs = import ./tools.nix pkgs;
        text = ''
          ${builtins.readFile ./run.sh}
          (($# == 0)) || fail 'Usage: nix run .#${name}'
          [[ -f flake.nix ]] || fail 'Run from the configuration flake root.'
          ${requirement}
          vm_dir=${./.}
          run_vm ${name} online ${platform} ${generation} ${image}
        '';
        strict = true;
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
