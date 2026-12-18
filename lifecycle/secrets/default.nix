{
  config,
  lib,
  options,
  pkgs,
  systemOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  variable = types.strMatching "[a-zA-Z_][a-zA-Z0-9_]*";
  directory = options.directories.type.nestedTypes.elemType;
  library = builtins.readFile ../common.sh + builtins.readFile ./secrets.sh;

  # Providers

  argv =
    types.addCheck (types.nonEmptyListOf types.str) (
      command: lib.hasPrefix "/" (toString (builtins.head command))
    )
    // {
      description = "command with an absolute executable path";
    };

  resolution = types.submodule {
    options = {
      name = mkOption {
        type = types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_.@/-]*";
        description = "Identity within the provider.";
      };
      get = mkOption {
        type = argv;
        description = "Prints the value. Exits 3 only when the entry is missing.";
      };
      store = mkOption {
        type = types.nullOr argv;
        default = null;
        description = "Replaces the value with standard input.";
      };
      requires = mkOption {
        type = types.listOf (
          types.submodule {
            options.secret = mkOption { type = reference; };
            options.check = mkOption {
              type = argv;
              description = "Validates a candidate for the required secret on standard input.";
            };
          }
        );
        default = [ ];
        description = "Secrets that must be provisioned and validated before this one is read.";
      };
    };
  };

  reference = types.attrTag (
    lib.mapAttrs (_: provider: mkOption { inherit (provider) type; }) config.secretProviders
  );

  resolve =
    ref:
    let
      tag = builtins.head (builtins.attrNames ref);
      secret = config.secretProviders.${tag}.resolve ref.${tag};
    in
    secret // { name = "${tag}/${secret.name}"; };

  # Profiles

  fields = {
    environment = mkOption {
      type = types.attrsOf types.str;
      default = { };
      description = "Plain values exported to the program.";
    };
    secrets = mkOption {
      type = types.attrsOf reference;
      default = { };
      description = "Values read at run time and exported to the program.";
    };
  };

  # Only names enter the type. Reading profile contents here would cause infinite recursion.
  profileRef =
    owner:
    types.attrTag {
      ${owner} = mkOption {
        type = types.enum (builtins.attrNames config.programs.${owner}.profiles);
      };
    };

  profiles =
    owner:
    mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = fields // {
              activation.directories = mkOption {
                type = types.listOf directory;
                default = [ ];
                description = "Home-relative directories that select this profile.";
              };
              ref = mkOption {
                type = profileRef owner;
                readOnly = true;
                description = "Reference to this profile.";
              };
            };
            config.ref.${owner} = name;
          }
        )
      );
      default = { };
    };

  defaultProfile = mkOption {
    type = types.submodule {
      options.default = mkOption {
        type = types.submodule { options = fields; };
        default = { };
      };
    };
    default = { };
  };

  # Read every secret before exporting any, so providers never see another credential.
  load =
    {
      secrets ? { },
      environment ? { },
    }:
    lib.concatMapAttrsStringSep "" (
      name: ref:
      let
        secret = resolve ref;
        storable = if secret.store == null then "0" else "1";
      in
      ''
        export -n ${name}
        ${name}=$(read_secret ${
          lib.escapeShellArgs (
            [
              secret.name
              storable
            ]
            ++ secret.get
          )
        }) || exit 1
      ''
    ) secrets
    + lib.optionalString (secrets != { }) ''
      export ${toString (builtins.attrNames secrets)}
    ''
    + exports environment;

  # Quote every value. ShellCheck reads an unquoted value such as test as a command.
  exports = lib.concatMapAttrsStringSep "" (
    name: value: "export ${name}='${builtins.replaceStrings [ "'" ] [ "'\\''" ] value}'\n"
  );

  command =
    {
      name,
      text,
      runtimeInputs ? [ ],
    }:
    pkgs.writeShellApplication {
      inherit name runtimeInputs;
      bashOptions = [ ];
      text = ''
        set +x
        ${library}
        ${text}
      '';
    };

  # Wrappers

  overrideVariable =
    name: "WORKBENCH_${lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] name)}_PROFILE";

  active = lib.filterAttrs (name: _: config.programs.${name}.profiles != { }) config.wrappers;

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

  # Provisioning

  consumers =
    lib.concatMap (name: builtins.attrValues config.programs.${name}.profiles) (
      builtins.attrNames active
    )
    ++ map (hook: hook.profiles.default) (builtins.attrValues config.hooks);

  entry =
    ref:
    let
      secret = resolve ref;
    in
    {
      key = secret.name;
      inherit secret;
    };

  closure = builtins.genericClosure {
    startSet = map entry (lib.concatMap (profile: builtins.attrValues profile.secrets) consumers);
    operator = item: map (requirement: entry requirement.secret) item.secret.requires;
  };

  requirements = lib.concatMap (
    item:
    map (requirement: {
      inherit (requirement) check;
      name = (resolve requirement.secret).name;
    }) item.secret.requires
  ) closure;

  storable = lib.filter (secret: secret.store != null) (map (item: item.secret) closure);
  storableNames = map (secret: secret.name) storable;
  secretChoices = "${lib.concatStringsSep ", " storableNames}.";
  checks =
    name:
    lib.unique (
      map (requirement: requirement.check) (
        lib.filter (requirement: requirement.name == name) requirements
      )
    );

  provision = lib.optionalString (storable != [ ]) ''
    set +x
    secret_names=(${lib.escapeShellArgs storableNames})

    get_secret() {
        case $1 in
            ${lib.concatMapStrings (secret: ''
              ${lib.escapeShellArg secret.name}) ${lib.escapeShellArgs secret.get} ;;
            '') storable}
        esac
    }

    provision_secret() {
        local name=$1 value
        export -n value

        case $name in
            ${lib.concatMapStringsSep " | " lib.escapeShellArg storableNames}) ;;
            *) fail "Unknown secret $name. Use: "${lib.escapeShellArg secretChoices} ;;
        esac
        [[ -t 0 ]] || fail "Run nix run .#secret -- provision $name in an interactive terminal."
        IFS= read -r -s -p "Workbench secret $name: " value || fail 'Cannot read the secret.'
        printf '\n' >&2
        [[ -n $value ]] || fail 'The secret cannot be empty.'

        case $name in
            ${lib.concatMapStrings (secret: ''
              ${lib.escapeShellArg secret.name})
                  ${lib.concatMapStrings (check: ''
                    printf '%s' "$value" | ${lib.escapeShellArgs check} \
                        || fail "Cannot validate $name. Kept the previous value."
                  '') (checks secret.name)}
                  printf '%s' "$value" | ${lib.escapeShellArgs secret.store} \
                      || fail "Cannot store $name."
                  ;;
            '') storable}
        esac
    }

    # Prompt only for confirmed missing entries.
    ensure_secrets() {
        local name status
        for name in "''${secret_names[@]}"; do
            get_secret "$name" >/dev/null </dev/null && continue
            status=$?
            ((status == 3)) || fail "Cannot check $name. Fix the error above and retry."
            provision_secret "$name"
        done
    }
  '';

  # Validation

  owners = lib.mapAttrs (_: program: program.profiles) (
    lib.filterAttrs (_: program: program ? profiles) config.programs
  );

  allProfiles =
    lib.concatLists (
      lib.mapAttrsToList (
        owner:
        lib.mapAttrsToList (
          name: profile: {
            label = "programs.${owner}.profiles.${name}";
            inherit profile;
          }
        )
      ) owners
    )
    ++ lib.mapAttrsToList (name: hook: {
      label = "hooks.${name}.profiles.default";
      profile = hook.profiles.default;
    }) config.hooks;

  passthroughVariables = lib.concatMap (settings: settings.passthrough.variables) (
    builtins.attrValues config.wrappers
  );
  secretVariables = lib.concatMap (entry: builtins.attrNames entry.profile.secrets) allProfiles;
  credentials = lib.unique (secretVariables ++ passthroughVariables);

  profileNames = owner: systemOptions.validateNames "${owner} profile names" identifier;
  nameErrors = lib.concatLists (lib.mapAttrsToList profileNames owners);

  profileErrors =
    { label, profile }:
    systemOptions.validateNames "variables in ${label}" variable (
      profile.secrets // profile.environment
    )
    ++ map (key: "Move ${key} from environment to secrets in ${label}.") (
      lib.intersectLists credentials (builtins.attrNames profile.environment)
    );

  duplicates = groups: lib.filterAttrs (_: entries: builtins.length entries > 1) groups;

  directoryErrors = lib.concatLists (
    lib.mapAttrsToList (
      owner: selectable:
      lib.mapAttrsToList (
        path: entries:
        "programs.${owner}.profiles ${
          lib.concatMapStringsSep " and " (entry: entry.profile) entries
        } both claim ${path}."
      ) (duplicates (lib.groupBy (claim: claim.path) (claims selectable)))
    ) owners
  );

  overrideErrors = lib.mapAttrsToList (
    variable: names: "Wrappers ${toString names} share ${variable}."
  ) (duplicates (lib.groupBy overrideVariable (builtins.attrNames config.wrappers)));
in
{
  options = {
    secretProviders = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            type = mkOption {
              type = types.optionType;
              description = "Type of an inline reference to this provider.";
            };
            resolve = mkOption {
              type = types.functionTo resolution;
              description = "Commands for one reference.";
            };
          };
        }
      );
      default = { };
    };

    wrappers = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            package = mkOption { type = types.package; };
            passthrough = {
              variables = mkOption {
                type = types.listOf variable;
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
        }
      );
      default = { };
      description = "Profile selection for programs.<name>.profiles.";
    };

    secretScripts = {
      hooks = mkOption {
        type = types.attrsOf (
          types.submodule {
            options.environment = mkOption { type = types.lines; };
            options.secrets = mkOption { type = types.lines; };
          }
        );
        internal = true;
        readOnly = true;
      };
      provision = mkOption {
        type = types.lines;
        internal = true;
        readOnly = true;
      };
    };
  };

  config = {
    _module.args.secretOptions = {
      inherit
        profiles
        profileRef
        defaultProfile
        resolve
        load
        command
        ;
    };

    errors =
      lib.optional (config.hooks ? secrets) "The hook name secrets is reserved for provisioning."
      ++ nameErrors
      ++ lib.concatMap profileErrors allProfiles
      ++ directoryErrors
      ++ overrideErrors;

    packages = lib.mapAttrsToList (name: settings: lib.hiPrio (wrapper name settings)) active;
    directories = lib.concatMap (
      name: map (claim: claim.path) (claims config.programs.${name}.profiles)
    ) (builtins.attrNames active);

    secretScripts = {
      hooks = lib.mapAttrs (
        _: hook:
        let
          inherit (hook.profiles.default) secrets environment;
        in
        {
          environment = exports environment;
          secrets = lib.optionalString (secrets != { }) ''
            set +x
            ${builtins.readFile ./secrets.sh}
            ${load { inherit secrets; }}
          '';
        }
      ) config.hooks;
      inherit provision;
    };
  };
}
