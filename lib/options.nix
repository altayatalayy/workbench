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

  # Both paths become literal Git config entries. Avoid patterns and path traversal.
  validPart = part: part != "." && part != ".." && builtins.match "[a-zA-Z0-9_. +@-]+" part != null;
  relativePath = path: lib.all validPart (lib.splitString "/" path);
  reserved = [
    "config"
    "projects.config"
  ];

  hook = types.submodule {
    options = {
      script = mkOption { type = types.path; };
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
    programs = lib.genAttrs names (name: lib.mkEnableOption name);
    packages = mkOption {
      type = types.listOf types.package;
      default = [ ];
    };

    dotfiles = mkOption {
      type = types.attrsOf (types.nullOr types.path);
      default = { };
      description = "Module dotfile directories. Set a group to null to omit it.";
    };

    git.directories = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            config = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            profile = mkOption {
              type = types.nullOr identifier;
              default = null;
            };
          };
        }
      );
      default = { };
      apply = lib.mapAttrs (
        directory: entry:
        let
          file = entry.config;
        in
        if !relativePath directory then
          throw "Invalid home-relative project directory: ${directory}"
        else if file != null && (!relativePath file || builtins.elem file reserved) then
          throw "Invalid Git config for ${directory}: ${file}"
        else
          entry
      );
    };

    git.github.secrets = secrets.option;
    netbird.secrets.default = mkOption {
      type = types.nullOr secrets.reference;
      default = null;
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
