{ pkgs, ... }:
{
  packages = [ pkgs.fd ];

  programs.claude.enable = false;
  programs.git.extraConfig = [ "user.config" ];
}
