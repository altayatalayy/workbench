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
  inherit (systemOptions) identifier;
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
            options.secret = mkOption {
              type = reference;
              description = "Required secret.";
            };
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
        description = "Name of a ${owner} profile.";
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
      description = "Profiles that a wrapper selects by directory or variable.";
    };

  defaultProfile = mkOption {
    type = types.submodule {
      options.default = mkOption {
        type = types.submodule { options = fields; };
        default = { };
        description = "The only profile.";
      };
    };
    default = { };
    description = "Values and secrets of a program that needs a single profile.";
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

  inherit
    (import ./wrappers.nix {
      inherit
        lib
        config
        command
        load
        ;
    })
    claims
    overrideVariable
    wrapper
    ;

  active = lib.filterAttrs (name: _: config.programs.${name}.profiles != { }) config.wrappers;

  # Provisioning

  provision = import ./provision.nix { inherit lib resolve; };
  consumers = lib.concatMap (name: builtins.attrValues config.programs.${name}.profiles) (
    builtins.attrNames active
  );
  all = provision (consumers ++ builtins.attrValues config.hooks);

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
      label = "hooks.${name}";
      profile = hook;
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
            package = mkOption {
              type = types.package;
              description = "Original program.";
            };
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
            options.environment = mkOption {
              type = types.lines;
              description = "Exports the plain values.";
            };
            options.secrets = mkOption {
              type = types.lines;
              description = "Asks for missing secrets and exports all of them.";
            };
          }
        );
        internal = true;
        readOnly = true;
        description = "Bash code for each hook.";
      };
      automatic = mkOption {
        type = types.lines;
        internal = true;
        readOnly = true;
        description = "Bash functions for the secrets that apply asks for.";
      };
      provision = mkOption {
        type = types.lines;
        internal = true;
        readOnly = true;
        description = "Bash functions for every secret, including those of hooks.";
      };
      stores = mkOption {
        type = types.listOf (
          types.submodule {
            options.name = mkOption {
              type = types.str;
              description = "Provider and identity of the secret.";
            };
            options.store = mkOption {
              type = argv;
              description = "Replaces the value with standard input.";
            };
          }
        );
        internal = true;
        readOnly = true;
        description = "Secrets of this configuration that a command can store.";
      };
    };
  };

  config = {
    _module.args.secretOptions = {
      inherit
        profiles
        profileRef
        defaultProfile
        fields
        resolve
        load
        command
        ;
      wrapper = name: wrapper name config.wrappers.${name};
    };

    errors = lib.flatten [
      nameErrors
      (lib.concatMap profileErrors allProfiles)
      directoryErrors
      overrideErrors
    ];

    packages = lib.mapAttrsToList (name: settings: lib.hiPrio (wrapper name settings)) active;
    directories = lib.concatMap (
      name: map (claim: claim.path) (claims config.programs.${name}.profiles)
    ) (builtins.attrNames active);

    secretScripts = {
      hooks = lib.mapAttrs (
        _: hook:
        let
          inherit (hook) secrets environment;
          prepare = (provision [ hook ]).script;
        in
        {
          environment = exports environment;
          secrets = lib.optionalString (secrets != { }) ''
            set +x
            ${prepare}
            ${lib.optionalString (prepare != "") "ensure_secrets"}
            ${builtins.readFile ./secrets.sh}
            ${load { inherit secrets; }}
          '';
        }
      ) config.hooks;
      automatic = (provision consumers).script;
      provision = all.script;
      stores = map (secret: { inherit (secret) name store; }) all.storable;
    };
  };
}
