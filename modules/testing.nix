{ config, lib, ... }:
let
  inherit (lib) mkOption types;
in
{
  options.testing.disabledPrograms = mkOption {
    type = types.listOf (types.enum (builtins.attrNames config.programs));
    default = [ ];
    description = "Programs that VM tests leave out, for example because of large downloads.";
  };
}
