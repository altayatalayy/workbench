{
  config,
  lib,
  pkgs,
  ...
}:
{
  config.hooks.claude = lib.mkIf config.programs.claude (
    import ../common.nix {
      inherit pkgs;
      script = ./lifecycle.sh;
    }
  );
}
