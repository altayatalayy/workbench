{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  dotfiles.personal = "dotfiles";
}
