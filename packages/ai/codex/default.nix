{
  config,
  lib,
  pkgs,
  ...
}:
{
  config.hooks.codex = lib.mkIf config.programs.codex.enable (
    import ../common.nix {
      inherit pkgs;
      script = ./lifecycle.sh;
    }
  );
}
