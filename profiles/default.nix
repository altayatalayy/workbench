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
    claude
    codex
    copilot
  ];

  desktop.imports = [
    alacritty
  ];

  infrastructure.imports = [
    shell
    git
    bws
    github
    netbird
  ];
}
