{ pkgs, ... }:
{
  platform = "ubuntu-26.04";
  packages = [ pkgs.fd ];

  programs.claude.enable = false;
  programs.git.extraConfig = [ "user.config" ];
}
