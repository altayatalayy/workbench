{ pkgs, ... }:
{
  platform = "ubuntu-26.04";
  packages = [ pkgs.fd ];

  programs.claude.enable = false;
  programs.git.extraConfig = [ "user.config" ];
  programs.netbird.enable = false;

  # Optional Bitwarden Secrets Manager and local keyring setup
  # Give each machine account read access to its secrets. Use the secret UUIDs below.
  # Install and update ask for missing account tokens and save them in your unlocked keyring.
  # To replace a token, run nix run .#secret -- provision bws work
  # Keep all token values out of Nix and Git.

  # programs.github.profiles = {
  #   "projects/work" = "work";
  #   "projects/personal" = "personal";
  # };
  # programs.github.secrets = {
  #   work.bws = {
  #     account = "work";
  #     id = "11111111-1111-1111-1111-111111111111";
  #   };
  #   personal.keyring = "github-personal";
  # };

  # programs.netbird.secrets.default.bws = {
  #   account = "work";
  #   id = "33333333-3333-3333-3333-333333333333";
  # };
}
