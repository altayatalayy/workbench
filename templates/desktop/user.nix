{ pkgs, ... }:
{
  platform = "ubuntu-26.04";
  packages = [ pkgs.fd ];

  # Optional. Every process running as you could use sudo without a password.
  # programs.passwordless-sudo.enable = true;

  programs.claude.enable = false;
  programs.git.extraConfig = [ "user.config" ];
}
