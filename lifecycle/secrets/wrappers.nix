{
  lib,
  config,
  command,
  load,
}:
let
  # Wrappers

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
    { package, passthrough }:
    let
      selectable = config.programs.${name}.profiles;
      names = builtins.attrNames selectable;
      override = overrideVariable name;
      directories = lib.sort (a: b: depth a.path > depth b.path) (claims selectable);
      fallback = if selectable ? default then "profile=default" else ''exec "$program" "$@"'';
      unset = variable: "-z \${${variable}:-}";
      ambient = lib.concatMapStringsSep " && " unset passthrough.variables;
      excluded = lib.optionalString (
        passthrough.except != [ ]
      ) "! { ${matches passthrough.except}; } && ";
      choices = "${override}. Use: ${lib.concatStringsSep ", " names}.";
    in
    command {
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
            "" | ${lib.concatMapStringsSep " | " lib.escapeShellArg names}) ;;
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
                  ${load { inherit (settings) secrets environment; }}
                  ;;
            '') selectable}
        esac
        exec "$program" "$@"
      '';
    };

in
{
  inherit claims overrideVariable wrapper;
}
