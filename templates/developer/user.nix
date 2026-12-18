{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  programs.git.extraConfig = [ "user.config" ];
}
