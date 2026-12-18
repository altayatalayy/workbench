{
  config,
  lib,
  pkgs,
  system,
  secrets,
}:
let
  hooks = import ../lifecycle/hook.nix {
    inherit config pkgs;
    auth = secrets;
  };
  dotfiles = lib.filterAttrs (_: path: path != null) config.dotfiles;
  lifecycle = import ../lifecycle {
    inherit
      config
      dotfiles
      hooks
      pkgs
      ;
  };

  bundle = pkgs.buildEnv {
    name = "workbench";
    paths = config.packages ++ [ lifecycle.generation ];
    pathsToLink = [
      "/bin"
      "/share"
    ];
    extraOutputsToInstall = [ "man" ];
  };

  commands = lifecycle.commands // hooks.commands;
  validate = [
    config.platform
    config.directories
    config.systemd.user.units
    (builtins.attrNames config.apt.repositories)
  ];
in
builtins.deepSeq validate {
  inherit config dotfiles;
  inherit (lifecycle) generation;
  inherit (hooks) order;
  outputs = {
    packages.${system}.default = bundle;
    apps.${system} = lib.mapAttrs (action: program: {
      type = "app";
      meta.description = "Workbench " + action;
      program = lib.getExe program;
    }) commands;
    checks.${system} = commands;
  };
}
