{
  lib,
  pkgs,
  providers,
}:
let
  inherit (lib) mkOption types;
  reference = types.attrTag (
    lib.mapAttrs (_: provider: mkOption { inherit (provider) type; }) providers
  );
  tag = ref: builtins.head (builtins.attrNames ref);
  hookName = name: "secret-${name}";

  runtime =
    refs:
    let
      selected = map (name: providers.${name}) (lib.unique (map tag refs));
      scripts = lib.unique (lib.concatMap (provider: provider.scripts) selected);
    in
    {
      runtimeInputs = lib.unique (lib.concatMap (provider: provider.runtimeInputs) selected);
      functions = "set +x\n" + lib.concatMapStringsSep "\n" builtins.readFile scripts;
    };

  load =
    variable: ref:
    let
      name = tag ref;
    in
    if builtins.match "[A-Z][A-Z0-9_]*" variable == null then
      throw "Invalid secret variable ${variable}"
    else
      ''
        ${variable}=$(${providers.${name}.get ref.${name}}) || exit 1
        export ${variable}
      '';
in
{
  inherit reference runtime load;
  dependencies = refs: lib.unique (map (ref: hookName (tag ref)) refs);

  provision =
    refs:
    let
      grouped = lib.groupBy tag refs;
      entries = lib.mapAttrs (
        name: group: providers.${name}.provision (map (ref: ref.${name}) group)
      ) grouped;
      ensure = _: entry: ''
        ${entry.check} >/dev/null || ${entry.prompt}
      '';
      hook =
        name: group:
        let
          env = runtime group;
        in
        lib.nameValuePair (hookName name) {
          inherit (env) runtimeInputs;
          runtimeEnv = { };
          secrets = { };
          after = [ ];
          script = ''
            ${env.functions}

            install() {
                ${lib.concatMapAttrsStringSep "" ensure entries.${name}}
            }

            update() { install; }
          '';
        };
      rotate =
        name: items:
        lib.concatMapAttrsStringSep "" (key: entry: ''
          (${lib.escapeShellArg "${name} ${key}"}) ${entry.prompt} ;;
        '') items;
      env = runtime refs;
    in
    {
      hooks = lib.mapAttrs' hook grouped;
      app = pkgs.writeShellApplication {
        name = "secret";
        bashOptions = [ ];
        inherit (env) runtimeInputs;
        text = ''
          ${builtins.readFile ../lifecycle/common.sh}
          ${env.functions}

          [[ $# == 3 && $1 == provision ]] || fail 'Usage: secret -- provision PROVIDER NAME'
          case "$2 $3" in
              ${lib.concatMapAttrsStringSep "" rotate entries}
              *) fail "Unknown secret provider or name: $2 $3." ;;
          esac
        '';
      };
    };

  option = mkOption {
    type = types.attrsOf reference;
    default = { };
  };

  withSecrets =
    {
      package,
      profiles,
      variable,
      skip ? "",
      select ? "",
    }:
    let
      named = removeAttrs profiles [ "default" ];
      match = name: ref: ''
        (${lib.escapeShellArg name})
            ${load variable ref}
            ;;
      '';
      env = runtime (lib.attrValues profiles);
      wrapper = pkgs.writeShellApplication {
        name = package.meta.mainProgram;
        bashOptions = [ ];
        inherit (env) runtimeInputs;
        text = ''
          ${env.functions}
          program=${lib.getExe package}
          ${skip}

          profile=default
          ${select}
          case "$profile" in
              ${lib.concatMapAttrsStringSep "" match named}
              *) ${lib.optionalString (profiles ? default) (load variable profiles.default)}
                 ;;
          esac
          exec "$program" "$@"
        '';
      };
    in
    {
      packages = [ package ] ++ lib.optional (profiles != { }) (lib.hiPrio wrapper);
      runtimeSecrets = lib.attrValues profiles;
    };
}
