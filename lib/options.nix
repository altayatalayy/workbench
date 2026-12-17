{ lib, names, ... }:
let
  inherit (lib) mkOption types;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  uuid = types.strMatching "[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}";
  secret = mkOption {
    type = types.nullOr uuid;
    default = null;
    description = "Optional Bitwarden Secrets Manager secret ID.";
  };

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
        type = types.attrsOf uuid;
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
      type = types.attrsOf (types.nullOr (types.strMatching "([a-zA-Z0-9_-]+/)*dotfiles"));
      default = { };
      description = "Checkout-relative Stow directories. Set a group to null to omit it.";
    };

    projects = mkOption {
      type = types.attrsOf (types.nullOr types.str);
      default = { };
      description = "Home-relative directories mapped to Git config paths or null.";
      apply = lib.mapAttrs (
        directory: file:
        if !relativePath directory then
          throw "Invalid home-relative project directory: ${directory}"
        else if file != null && (!relativePath file || builtins.elem file reserved) then
          throw "Invalid Git config for ${directory}: ${file}"
        else
          file
      );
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

    github.tokenId = secret;
    netbird.setupKeyId = secret;
  };
}
