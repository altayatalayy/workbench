{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  programs.git.extraConfig = [ "user.config" ];

  # Optional Bitwarden Secrets Manager setup
  # Give each machine account read access to its secrets. Use the secret UUIDs below.
  # Install and update ask for missing account tokens and save them in your unlocked keyring.
  # To replace a token, run nix run .#secret -- provision work
  # Keep all token values out of Nix and Git.

  # programs.github.profiles = {
  #   "projects/work" = "work";
  #   "projects/personal" = "personal";
  # };
  # programs.github.secrets = {
  #   work = {
  #     account = "work";
  #     id = "11111111-1111-1111-1111-111111111111";
  #   };
  #   personal = {
  #     account = "personal";
  #     id = "22222222-2222-2222-2222-222222222222";
  #   };
  # };

  # programs.netbird.secrets.default = {
  #   account = "work";
  #   id = "33333333-3333-3333-3333-333333333333";
  # };
}
