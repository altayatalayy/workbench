{ inputs }:
let
  inherit (inputs.nixpkgs) lib;
  names = [
    "ai"
    "alacritty"
    "direnv"
    "docker"
    "fonts"
    "git"
    "github"
    "neovim"
    "netbird"
    "recall"
    "secrets"
    "shell"
    "tmux"
    "utilities"
    "zsh"
  ];

  modules = lib.genAttrs names (name: {
    _file = "workbench/${name}";
    programs.${name} = lib.mkDefault true;
  });

  groups = { config, pkgs, ... }: {
    config = lib.mkMerge (
      map (
        name:
        lib.mkIf config.programs.${name} (
          import (../packages + "/${name}") {
            inherit
              config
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
      evaluated = lib.evalModules {
        specialArgs = { inherit pkgs names; };
        modules = [
          ./options.nix
          groups
        ]
        ++ modules;
      };
    in
    import ./build.nix {
      inherit (evaluated) config;
      inherit lib pkgs system;
    };
in
{
  inherit modules;
  profiles = import ../profiles { inherit modules; };
  lib.mkWorkbench = args: (evaluate args).outputs;
  inherit evaluate;
}
