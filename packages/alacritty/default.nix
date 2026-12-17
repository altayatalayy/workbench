{ pkgs, lib, ... }:
{
  programs.zsh = lib.mkDefault true;
  programs.fonts = lib.mkDefault true;

  packages = with pkgs; [
    alacritty
  ];
  dotfiles.alacritty = lib.mkDefault "packages/alacritty/dotfiles";
}
