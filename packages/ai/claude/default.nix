{
  config,
  lib,
  pkgs,
  ...
}:
{
  config.hooks.claude = lib.mkIf config.programs.claude.enable (
    import ../common.nix {
      inherit pkgs;
      script = ./lifecycle.sh;
    }
  );
}
