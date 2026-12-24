# Types and helpers that the modules share.
{ lib, pkgs }:
let
  inherit (lib) mkOption types;
  bashCode = types.coercedTo types.path builtins.readFile types.lines;
  # Replace each @name@ in a file. The build fails when a placeholder has no value.
  template =
    file: values:
    pkgs.replaceVars file (
      lib.filterAttrs (name: _: lib.hasInfix "@${name}@" (builtins.readFile file)) values
    );
  validPart = part: part != "." && part != ".." && builtins.match "[a-zA-Z0-9_. +@-]+" part != null;
in
{
  inherit bashCode template;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  variable = types.strMatching "[a-zA-Z_][a-zA-Z0-9_]*";
  unit = types.strMatching "[a-zA-Z0-9_@-]+[.](service|timer|socket|target|path)";
  homePath = types.addCheck types.str (path: lib.all validPart (lib.splitString "/" path)) // {
    description = "home-relative path";
  };

  # An option whose definitions from several modules add up.
  list =
    description: type:
    mkOption {
      inherit description;
      type = types.listOf type;
      default = [ ];
      apply = lib.unique;
    };

  # An option whose entries another module can omit with null.
  omittable =
    description: type:
    mkOption {
      inherit description;
      type = types.attrsOf (types.nullOr type);
      default = { };
      apply = lib.filterAttrs (_: value: value != null);
    };

  # Options of a module that brings its own Bash code.
  scriptOptions = {
    script = mkOption {
      type = bashCode;
      description = "Bash code or the path of a script.";
    };
    runtimeInputs = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Packages whose commands the script calls.";
    };
  };

  validateNames =
    label: type: values:
    let
      invalid = lib.filter (name: !type.check name) (builtins.attrNames values);
    in
    lib.optional (invalid != [ ]) "Invalid ${label}: ${lib.concatStringsSep ", " invalid}";

  # Bash code that calls a function, or nothing without arguments.
  call = name: args: lib.optionalString (args != [ ]) "${name} ${lib.escapeShellArgs args}";

  # Package a directory of systemd user units. Each unit can use any of the values as @name@.
  userUnits =
    directory: values:
    let
      unit = name: _: {
        name = "lib/systemd/user/${name}";
        value = template (directory + "/${name}") values;
      };
    in
    pkgs.linkFarm "user-units" (lib.mapAttrs' unit (builtins.readDir directory));

  # Build a program with the shared functions. A strict one stops at the first failing command.
  program =
    {
      name,
      text,
      runtimeInputs ? [ ],
      strict ? false,
    }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.coreutils ] ++ runtimeInputs;
      bashOptions = lib.optionals strict [
        "errexit"
        "nounset"
        "pipefail"
      ];
      # A program calls only some of the shared functions.
      excludeShellChecks = [ "SC2329" ];
      text = builtins.readFile ./common.sh + text;
    };
}
