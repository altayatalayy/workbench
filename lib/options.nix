{
  lib,
  names,
  secrets,
  ...
}:
let
  inherit (lib) mkOption types;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  signingKey = mkOption {
    type = types.nullOr types.package;
    default = null;
    description = "Pinned repository signing key, or null to skip repository setup.";
  };

  validPart = part: part != "." && part != ".." && builtins.match "[a-zA-Z0-9_. +@-]+" part != null;

  hook = types.submodule {
    options = {
      script = mkOption { type = types.coercedTo types.path builtins.readFile types.lines; };
      runtimeInputs = mkOption {
        type = types.listOf types.package;
        default = [ ];
      };
      runtimeEnv = mkOption {
        type = types.attrsOf types.str;
        default = { };
      };
      after = mkOption {
        type = types.listOf identifier;
        default = [ ];
      };
      secrets = mkOption {
        type = types.attrsOf secrets.reference;
        default = { };
      };
    };
  };
in
{
  options = {
    programs = lib.genAttrs names (name: {
      enable = lib.mkEnableOption name;
    });
    packages = mkOption {
      type = types.listOf types.package;
      default = [ ];
    };

    dotfiles = mkOption {
      type = types.attrsOf (types.nullOr (types.either types.path types.package));
      default = { };
      description = "Stow directory or executable renderer. Set a group to null to omit it.";
    };

    directories = mkOption {
      type = types.listOf (
        types.addCheck types.str (directory: lib.all validPart (lib.splitString "/" directory))
      );
      default = [ ];
      apply = lib.unique;
      description = "Home-relative directories to create and preserve on uninstall.";
    };

    errors = mkOption {
      type = types.listOf types.str;
      default = [ ];
      internal = true;
    };

    secretProviders = mkOption {
      type = types.attrsOf types.raw;
      default = { };
      internal = true;
    };

    runtimeSecrets = mkOption {
      type = types.listOf secrets.reference;
      default = [ ];
      internal = true;
    };

    hooks = mkOption {
      type = types.attrsOf hook;
      default = { };
    };

    ubuntu = {
      dockerKey = signingKey;
      netbirdKey = signingKey;
      packages = mkOption {
        type = types.listOf (types.strMatching "[a-z0-9][a-z0-9+.-]+");
        default = [ ];
      };
    };
  };
}
