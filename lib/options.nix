{
  config,
  lib,
  names,
  secrets,
  ...
}:
let
  inherit (lib) mkOption types;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  unit = types.strMatching "[a-zA-Z0-9_@-]+[.](service|timer|socket|target)";
  aptPackage = types.strMatching "[a-z0-9][a-z0-9+.-]+";

  list =
    type:
    mkOption {
      type = types.listOf type;
      default = [ ];
      apply = lib.unique;
    };

  validateNames =
    type: values:
    let
      invalid = lib.filter (key: !type.check key) (builtins.attrNames values);
    in
    if invalid == [ ] then values else throw "Invalid names: ${lib.concatStringsSep ", " invalid}";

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

    platform = mkOption {
      type = types.enum [ "ubuntu-26.04" ];
      default = "ubuntu-26.04";
    };

    supportedPlatforms = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
    };

    apt = {
      packages = list aptPackage;
      conflicts = list aptPackage;
      repositories = mkOption {
        apply = validateNames identifier;
        type = types.attrsOf (
          types.submodule {
            options = {
              key = mkOption { type = types.package; };
              source = mkOption { type = types.path; };
            };
          }
        );
        default = { };
      };
    };

    snap.packages = list (types.strMatching "[a-z0-9]+(-[a-z0-9]+)*");
    groups = list (types.strMatching "[a-z_][a-z0-9_-]*");
    systemd.system.units = list unit;
    systemd.user = {
      packages = list types.package;
      units = mkOption {
        apply = validateNames unit;
        type = types.attrsOf (types.nullOr (types.strMatching "[a-zA-Z0-9_-]+[.]target"));
        default = { };
        description = "User unit names mapped to their target, or null for activation on demand.";
      };
    };

    preflight = mkOption {
      type = types.lines;
      default = "";
    };
    postApt = mkOption {
      type = types.lines;
      default = "";
    };
  };

  config.apt.packages = lib.mkIf (config.snap.packages != [ ]) [ "snapd" ];
}
