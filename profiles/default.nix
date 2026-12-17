{ modules }:
with modules;
{
  minimal.imports = [
    zsh
    git
    utilities
  ];

  developer.imports = [
    zsh
    git
    neovim
    tmux
    direnv
    docker
    ai
  ];

  desktop.imports = [
    zsh
    alacritty
    fonts
    recall
  ];

  infrastructure.imports = [
    shell
    git
    secrets
    github
    netbird
  ];
}
