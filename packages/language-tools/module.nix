{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.language-tools.enable {
    packages = [ (import ./package.nix { inherit pkgs; }) ];
  };
}
