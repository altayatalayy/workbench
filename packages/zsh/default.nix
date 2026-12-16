{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  zsh
  zsh-autosuggestions
  zsh-syntax-highlighting

  # Used by .zshrc and tmux_sessions
  fzf

  (lifecycleHook {
    name = "zsh";
    script = ./lifecycle.sh;
  })
]
