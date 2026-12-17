{ pkgs, lib, ... }:
{
  programs.shell = lib.mkDefault true;

  packages = with pkgs; [
    zsh
    zsh-autosuggestions
    zsh-syntax-highlighting

    # Used by .zshrc and tmux_sessions
    fzf
  ];
  dotfiles.zsh = lib.mkDefault "packages/zsh/dotfiles";
}
