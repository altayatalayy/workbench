{ pkgs, secrets, ... }:
{
  packages = [
    pkgs.bitwarden-cli
    pkgs.libsecret
    secrets.bws
  ];
}
