{ inputs }:
let
  inherit (inputs.nixpkgs) lib;
  names = [
    "ai"
    "alacritty"
    "bws"
    "direnv"
    "docker"
    "fonts"
    "git"
    "github"
    "neovim"
    "netbird"
    "recall"
    "shell"
    "tmux"
    "utilities"
    "zsh"
  ];

  modules = lib.genAttrs names (name: {
    _file = "workbench/${name}";
    programs.${name} = lib.mkDefault true;
  });

  groups =
    {
      config,
      pkgs,
      secrets,
      ...
    }:
    {
      config = lib.mkMerge (
        map (
          name:
          lib.mkIf config.programs.${name} (
            import (../packages + "/${name}") {
              inherit
                config
                secrets
                pkgs
                inputs
                lib
                ;
            }
          )
        ) names
      );
    };

  evaluate =
    {
      modules,
      system ? "x86_64-linux",
    }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      secrets = import ./secrets.nix { inherit pkgs lib; };
      evaluated = lib.evalModules {
        specialArgs = { inherit pkgs names secrets; };
        modules = [
          ./options.nix
          groups
        ]
        ++ modules;
      };
    in
    import ./build.nix {
      inherit (evaluated) config;
      inherit
        lib
        pkgs
        system
        secrets
        ;
    };
in
{
  inherit modules;
  profiles = import ../profiles { inherit modules; };
  lib.mkWorkbench = args: (evaluate args).outputs;
  inherit evaluate;
}
