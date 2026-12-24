{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;

  bundle = pkgs.buildEnv {
    name = "workbench";
    paths = config.packages ++ [ config.lifecycle.generation ];
    pathsToLink = [
      "/bin"
      "/share"
    ];
    extraOutputsToInstall = [ "man" ];
  };
in
{
  options = {
    packages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Nix packages to install in the Workbench profile.";
    };

    commands = mkOption {
      type = types.attrsOf types.package;
      default = { };
      internal = true;
      description = "Programs to run from the configuration flake.";
    };

    errors = mkOption {
      type = types.listOf types.str;
      default = [ ];
      internal = true;
      description = "Problems that stop the build.";
    };

    outputs = mkOption {
      type = types.attrsOf (types.attrsOf types.raw);
      internal = true;
      readOnly = true;
      description = "Flake outputs for one system.";
    };
  };

  config.outputs = {
    packages.default = bundle;
    apps = lib.mapAttrs (action: program: {
      type = "app";
      meta.description = "Workbench ${action}";
      program = lib.getExe program;
    }) config.commands;
    checks = config.commands // {
      default = bundle;
    };
  };
}
