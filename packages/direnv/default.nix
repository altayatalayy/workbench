{ pkgs, lib, ... }:
{
  programs.shell = lib.mkDefault true;

  packages = with pkgs; [
    direnv
    nix-direnv
  ];
  dotfiles.direnv = lib.mkDefault "packages/direnv/dotfiles";
}
