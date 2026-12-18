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
    chromium
    ({ lib, ... }: { programs.chromium.defaultBrowser = lib.mkDefault true; })
  ];

  infrastructure.imports = [
    shell
    git
    bws
    github
    netbird
  ];
}
