{ pkgs, inputs }:
let
  lifecycleHook = import ../lifecycle/hook.nix { inherit pkgs; };

  groups = map (path: import path { inherit pkgs inputs lifecycleHook; }) [
    ./ai
    ./alacritty
    ./direnv
    ./fonts
    ./git
    ./neovim
    ./recall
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
