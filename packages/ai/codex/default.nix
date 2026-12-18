{
  config,
  lib,
  pkgs,
  ...
}:
{
  config.hooks.codex = lib.mkIf config.programs.codex (
    import ../common.nix {
      inherit pkgs;
      script = ./lifecycle.sh;
    }
  );
}
