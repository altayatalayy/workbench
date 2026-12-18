{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  git.extraConfig = [ "user.config" ];
}
