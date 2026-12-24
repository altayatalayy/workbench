{
  config,
  lib,
  secretOptions,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) wrappers;
  names = builtins.attrNames wrappers;
  profilesOf = name: config.programs.${name}.profiles;

  overrideVariable =
    name: "WORKBENCH_${lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] name)}_PROFILE";

  matches =
    rules:
    lib.concatMapStringsSep " || " (
      rule:
      "[[ $# -ge ${toString (builtins.length rule)}${
        lib.concatImapStrings (
          index: argument: " && \${${toString index}} == ${lib.escapeShellArg argument}"
        ) rule
      } ]]"
    ) rules;

  claims =
    selectable:
    lib.concatLists (
      lib.mapAttrsToList (
        profile: settings:
        map (path: { inherit path profile; }) (lib.unique (settings.activation.directories or [ ]))
      ) selectable
    );

  depth = path: builtins.length (lib.splitString "/" path);

  wrapper =
    name:
    { package, passthrough, ... }:
    let
      selectable = profilesOf name;
      profiles = builtins.attrNames selectable;
      override = overrideVariable name;
      directories = lib.sort (a: b: depth a.path > depth b.path) (claims selectable);
      fallback = if selectable ? default then "profile=default" else ''exec "$program" "$@"'';
      unset = variable: "-z \${${variable}:-}";
      ambient = lib.concatMapStringsSep " && " unset passthrough.variables;
      excluded = lib.optionalString (
        passthrough.except != [ ]
      ) "! { ${matches passthrough.except}; } && ";
      choices = "${override}. Use: ${lib.concatStringsSep ", " profiles}.";
    in
    secretOptions.command {
      name = package.meta.mainProgram or name;
      text = ''
        program=${lib.getExe package}
        ${lib.optionalString (passthrough.arguments != [ ]) ''
          if ${excluded}{ ${matches passthrough.arguments}; }; then
              exec "$program" "$@"
          fi
        ''}
        profile=''${${override}:-}
        case $profile in
            "" | ${lib.concatMapStringsSep " | " lib.escapeShellArg profiles}) ;;
            *) fail "Unknown profile $profile in "${lib.escapeShellArg choices} ;;
        esac

        if [[ -z $profile ]]; then
            ${lib.optionalString (ambient != "") ''[[ ${ambient} ]] || exec "$program" "$@"''}
            ${
              if directories == [ ] then
                fallback
              else
                ''
                  home=$(cd -P -- "$HOME" && pwd -P) || fail 'Cannot resolve HOME.'
                  directory=$(pwd -P) || fail 'Cannot resolve the current directory.'
                  case $directory/ in
                      ${lib.concatMapStrings (claim: ''
                        "$home"/${lib.escapeShellArg claim.path}/*)
                            profile=${lib.escapeShellArg claim.profile}
                            ;;
                      '') directories}
                      *) ${fallback} ;;
                  esac
                ''
            }
        fi

        case $profile in
            ${lib.concatMapAttrsStringSep "" (profile: settings: ''
              ${lib.escapeShellArg profile})
                  ${secretOptions.load { inherit (settings) secrets environment; }}
                  ;;
            '') selectable}
        esac
        exec "$program" "$@"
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
            passthrough = {
              variables = mkOption {
                type = types.listOf utils.variable;
                default = [ ];
                description = "Credentials that run the original program when set.";
              };
              arguments = mkOption {
                type = types.listOf (types.nonEmptyListOf types.str);
                default = [ ];
                description = "Leading arguments that run the original program.";
              };
              except = mkOption {
                type = types.listOf (types.nonEmptyListOf types.str);
                default = [ ];
                description = "Leading arguments that select a profile despite arguments.";
              };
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
    directories = lib.concatMap (name: map (claim: claim.path) (claims (profilesOf name))) names;
  };
}
