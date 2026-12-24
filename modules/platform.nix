{
  config,
  lib,
  pkgs,
  platforms,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) platform;
  inherit (pkgs.stdenv.hostPlatform) system;

  excludes = target: lib.filterAttrs (_: supported: !(builtins.elem target supported));
  unsupported = builtins.attrNames (
    excludes platform config.supportedPlatforms // excludes system config.supportedSystems
  );
in
{
  options = {
    platform = mkOption {
      type = types.enum (builtins.attrNames platforms.releases);
      default = platforms.default;
      description = "Distribution and release of this machine.";
    };

    supportedPlatforms = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
      description = "Platforms that a module supports. Others reject the configuration.";
    };

    supportedSystems = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
      description = "Nix systems that a module supports, such as x86_64-linux.";
    };
  };

  config.errors = lib.optional (
    unsupported != [ ]
  ) "${platform} (${system}) excludes: ${lib.concatStringsSep ", " unsupported}";
}
