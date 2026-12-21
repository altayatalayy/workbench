{ pkgs, ... }:
{
  platform = "ubuntu-26.04";
  packages = [ pkgs.fd ];

  # Optional. Every process running as you could use sudo without a password.
  # programs.passwordless-sudo.enable = true;

  programs.claude.enable = false;
  programs.git.extraConfig = [ "user.config" ];
  programs.netbird.enable = false;

  # Optional Bitwarden Secrets Manager and local keyring setup
  # Add config to the module arguments on the first line.
  # Give each machine account read access to its secrets. Use the secret UUIDs below.
  # Install and update ask for missing tokens and save them in your unlocked keyring.
  # To replace a token, run nix run .#secret -- provision keyring/bws-work
  # Keep all token values out of Nix and Git.

  # programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";

  # programs.github.profiles = {
  #   default.secrets.GH_TOKEN.keyring.name = "github-personal";
  #   work = {
  #     activation.directories = [ "projects/work" ];
  #     secrets.GH_TOKEN.bws = {
  #       profile = config.programs.bws.profiles.work.ref;
  #       id = "11111111-1111-1111-1111-111111111111";
  #     };
  #   };
  # };

  # programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY.bws = {
  #   profile = config.programs.bws.profiles.work.ref;
  #   id = "33333333-3333-3333-3333-333333333333";
  # };
}
