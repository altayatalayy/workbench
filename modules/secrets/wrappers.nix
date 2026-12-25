{
  config,
  lib,
  secretOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) wrappers;
  names = builtins.attrNames wrappers;
  profilesOf = name: config.programs.${name}.profiles;

  overrideVariable =
    name: "WORKBENCH_${lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] name)}_PROFILE";

  claims =
    selectable:
    lib.concatLists (
      lib.mapAttrsToList (
        profile: cfg: map (path: { inherit path profile; }) (lib.unique (cfg.directories or [ ]))
      ) selectable
    );

  depth = path: builtins.length (lib.splitString "/" path);

  wrapper =
    name:
    { package, required, ... }:
    let
      selectable = profilesOf name;
      override = overrideVariable name;
      choices = lib.concatStringsSep ", " (builtins.attrNames selectable);
      fallback = if selectable ? default then "default" else "''";
      directories = lib.sort (a: b: depth a.path > depth b.path) (claims selectable);
      loadProfile =
        profile: settings:
        let
          inherit (settings) secrets environment;
          variables = builtins.attrNames (secrets // environment);
        in
        ''
          ${lib.escapeShellArg profile})
              already_set ${lib.escapeShellArgs variables} && return 0
              ${secretOptions.load {
                inherit secrets environment;
                optional = true;
              }}
              ;;
        '';
    in
    secretOptions.command {
      name = package.meta.mainProgram or name;
      text =
        if required then
          ''
            ${secretOptions.load { inherit (selectable.default) secrets environment; }}
            exec ${lib.getExe package} "$@"
          ''
        else
          ''
            load_profile() {
                case $1 in
                    ${lib.concatMapAttrsStringSep "" loadProfile selectable}
                    *) fail "Unknown profile $1 in ${override}. Use: ${choices}." ;;
                esac
                return 0
            }

            ${builtins.readFile ./wrapper.sh}
            activate_profile ${override} ${fallback} \
                ${lib.escapeShellArgs (
                  lib.concatMap (claim: [
                    claim.path
                    claim.profile
                  ]) directories
                )}
            exec ${lib.getExe package} "$@"
          '';
    };

  duplicates = groups: lib.filterAttrs (_: entries: builtins.length entries > 1) groups;

  directoryErrors = lib.concatMap (
    name:
    lib.mapAttrsToList (
      path: entries:
      "programs.${name}.profiles ${
        lib.concatMapStringsSep " and " (entry: entry.profile) entries
      } both claim ${path}."
    ) (duplicates (lib.groupBy (claim: claim.path) (claims (profilesOf name))))
  ) names;

  overrideErrors = lib.mapAttrsToList (
    variable: names: "Wrappers ${toString names} share ${variable}."
  ) (duplicates (lib.groupBy overrideVariable names));

  active = lib.filterAttrs (name: _: profilesOf name != { }) wrappers;
in
{
  options.wrappers = mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, config, ... }:
        {
          options = {
            program = mkOption {
              type = types.package;
              internal = true;
              readOnly = true;
              description = "Program that selects a profile and runs the original.";
            };
            package = mkOption {
              type = types.package;
              description = "Original program.";
            };
            required = mkOption {
              type = types.bool;
              internal = true;
              default = false;
              description = "Always load the default profile for an internal command.";
            };
          };
          config.program = wrapper name config;
        }
      )
    );
    default = { };
    description = "Profile selection for programs.<name>.profiles.";
  };

  config = {
    errors = directoryErrors ++ overrideErrors;
    packages = lib.mapAttrsToList (_: settings: lib.hiPrio settings.program) active;
  };
}
