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
  writeList = name: entries: pkgs.writeText name (lib.concatLines (map (item: "${item}") entries));
  manifest = pkgs.linkFarm "workbench-manifest" (
    hooks.files
    // {
      "share/workbench/host.sh" = pkgs.writeText "host.sh" (
        import ../platforms {
          inherit lib;
          inherit (config) ubuntu;
        }
      );
      "share/workbench/order" = writeList "order" hooks.order;
      "share/workbench/directories" = writeList "directories" config.directories;
      "share/workbench/dotfiles" = writeList "dotfiles" (lib.attrValues dotfiles);
    }
  );

  bundle = pkgs.buildEnv {
    name = "workbench";
    paths = config.packages ++ [ manifest ];
    pathsToLink = [
      "/bin"
      "/share"
    ];
    extraOutputsToInstall = [ "man" ];
  };

  commands = import ../lifecycle { inherit pkgs; } // hooks.commands;
in
{
  inherit config dotfiles;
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
