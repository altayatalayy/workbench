{
  lib,
  config,
  pkgs,
  ...
}:
let
  bws = import ./package.nix { inherit pkgs; };
in
{
  config = lib.mkIf config.programs.bws.enable {
    programs.keyring.enable = true;
    packages = [
      pkgs.bitwarden-cli
      bws
    ];
    secretProviders.bws = import ./provider.nix {
      inherit lib pkgs bws;
      inherit (config.secretProviders) keyring;
    };
  };
}
