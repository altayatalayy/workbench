{
  config,
  lib,
  platforms,
  secretOptions,
  systemOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (systemOptions) identifier;
  validPart = part: part != "." && part != ".." && builtins.match "[a-zA-Z0-9_. +@-]+" part != null;

  names = builtins.attrNames config.hooks;
  dependencies = lib.concatMap (name: config.hooks.${name}.after) names;
  missing = lib.subtractLists names dependencies;
  self = lib.filter (name: builtins.elem name config.hooks.${name}.after) names;
  sorted = lib.toposort (a: b: builtins.elem a config.hooks.${b}.after) names;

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
    commands = mkOption {
      type = types.attrsOf types.package;
      default = { };
      internal = true;
      description = "Programs to run from the configuration flake.";
    };

    packages = mkOption {
      type = types.listOf types.package;
      default = [ ];
    };

    overrides = mkOption {
      type = types.listOf types.path;
      default = [ ];
      description = "Override directories in increasing priority, before the active checkout.";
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

    hookOrder = mkOption {
      type = types.listOf identifier;
      internal = true;
      readOnly = true;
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
      type = types.coercedTo types.str lib.singleton (types.listOf types.str);
      default = [ ];
    };
  };

  config.hookOrder = sorted.result or [ ];
  config.errors =
    lib.optional (config.hooks ? secrets) "The hook name secrets is reserved for provisioning."
    ++ systemOptions.validateNames "hook names" identifier config.hooks
    ++ map (name: "Hook ${name} depends on itself.") self
    ++ lib.optional (missing != [ ]) "Missing hooks: ${lib.concatStringsSep ", " missing}"
    ++ lib.optional (
      sorted ? cycle
    ) "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}";
}
