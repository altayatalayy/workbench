{
  config,
  lib,
  pkgs,
  ...
}:
{
  config.hooks.copilot = lib.mkIf config.programs.copilot.enable (
    import ../common.nix {
      inherit pkgs;
      script = ./lifecycle.sh;
    }
  );
}
