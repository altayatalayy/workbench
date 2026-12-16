{ pkgs }:
let
  lifecycleHook = import ../lifecycle/hook.nix { inherit pkgs; };

  groups = map (path: import path { inherit pkgs lifecycleHook; }) [
    ./ai
    ./alacritty
    ./direnv
    ./fonts
    ./git
    ./neovim
    ./secrets
    ./shell
    ./tmux
    ./utilities
    ./zsh
  ];
in
pkgs.buildEnv {
  name = "workbench";
  paths = builtins.concatLists groups;

  pathsToLink = [
    "/bin"
    "/share"
  ];
  extraOutputsToInstall = [ "man" ];
}
