{
  config,
  lib,
  pkgs,
}:
let
  hooks = import ../lifecycle/hook.nix { inherit config pkgs; };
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

  commands = lifecycle.commands // hooks.commands // config.commands;
in
builtins.deepSeq config.directories {
  inherit config dotfiles;
  inherit (lifecycle) generation;
  inherit (hooks) order;
  outputs = {
    packages.default = bundle;
    apps = lib.mapAttrs (action: program: {
      type = "app";
      meta.description = "Workbench " + action;
      program = lib.getExe program;
    }) commands;
    checks = commands // {
      default = bundle;
    };
  };
}
