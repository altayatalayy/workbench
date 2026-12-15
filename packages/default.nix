pkgs:
let
  groups = map (path: import path pkgs) [
    ./alacritty
    ./tmux
    ./neovim
    ./zsh
    ./shell
    ./git
    ./direnv

    ./fonts.nix
    ./utilities.nix
    ./secrets.nix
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
