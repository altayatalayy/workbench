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

  scripted = {
    script = mkOption {
      type = types.coercedTo types.path builtins.readFile types.lines;
      description = "Bash code or the path of a script.";
    };
    runtimeInputs = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Packages whose commands the script calls.";
    };
  };

  hook = types.submodule {
    options =
      scripted
      // secretOptions.fields
      // {
        after = mkOption {
          type = types.listOf identifier;
          default = [ ];
          description = "Hooks that run before this one.";
        };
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
      description = "Nix packages to install in the Workbench profile.";
    };

    overrides = mkOption {
      type = types.listOf types.path;
      default = [ ];
      description = "Override directories in increasing priority, before the active checkout.";
    };

    dotfiles = mkOption {
      type = types.attrsOf (types.nullOr (types.either types.path types.package));
      default = { };
      description = "Directories that mirror the home directory. Null omits a group.";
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
      description = "Problems that stop the build.";
    };

    hookOrder = mkOption {
      type = types.listOf identifier;
      internal = true;
      readOnly = true;
      description = "Hook names, sorted by their dependencies.";
    };

    hooks = mkOption {
      type = types.attrsOf hook;
      default = { };
      description = "Scripts that install and clean up what no other setting covers.";
    };

    healthchecks = mkOption {
      type = types.attrsOf (types.nullOr (types.submodule { options = scripted; }));
      default = { };
      description = "Read-only scripts that fail when a package does not work. Null omits one.";
    };

    testing.disabledPrograms = mkOption {
      type = types.listOf (types.enum (builtins.attrNames config.programs));
      default = [ ];
      description = "Programs that VM tests leave out, for example because of large downloads.";
    };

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

  config.hookOrder = sorted.result or [ ];
  config.errors =
    systemOptions.validateNames "healthcheck names" identifier config.healthchecks
    ++ systemOptions.validateNames "hook names" identifier config.hooks
    ++ map (name: "Hook ${name} depends on itself.") self
    ++ lib.optional (missing != [ ]) "Missing hooks: ${lib.concatStringsSep ", " missing}"
    ++ lib.optional (
      sorted ? cycle
    ) "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}";
}
