{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = {
    packages = lib.optional config.programs.keyring.enable pkgs.libsecret;
    secretProviders.keyring = import ./provider.nix { inherit lib pkgs; };
  };
}
