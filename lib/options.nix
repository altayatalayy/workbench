{
  lib,
  names,
  platforms,
  secretOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  validPart = part: part != "." && part != ".." && builtins.match "[a-zA-Z0-9_. +@-]+" part != null;

  hook = types.submodule {
    options = {
      script = mkOption { type = types.coercedTo types.path builtins.readFile types.lines; };
      runtimeInputs = mkOption {
        type = types.listOf types.package;
        default = [ ];
      };
      after = mkOption {
        type = types.listOf identifier;
        default = [ ];
      };
      profiles = secretOptions.defaultProfile;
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
        // {
          description = "home-relative directory";
        }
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

    hooks = mkOption {
      type = types.attrsOf hook;
      default = { };
    };

    platform = mkOption {
      type = types.enum (builtins.attrNames platforms.releases);
      default = platforms.default;
    };

    supportedPlatforms = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
    };

    supportedSystems = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
    };

    preflight = mkOption {
      type = types.lines;
      default = "";
    };
  };
}
