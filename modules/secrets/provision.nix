{ lib, resolve }:
consumers:
let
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
  checks =
    name:
    lib.unique (
      map (requirement: requirement.check) (
        lib.filter (requirement: requirement.name == name) requirements
      )
    );

in
{
  inherit storable;
  script = lib.optionalString (storable != [ ]) ''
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
            ${lib.concatMapStrings (secret: ''
              ${lib.escapeShellArg secret.name})
                  prompt_secret "$name"
                  ${lib.concatMapStrings (check: ''
                    printf '%s' "$value" | ${lib.escapeShellArgs check} \
                        || fail "Cannot validate $name. Kept the previous value."
                  '') (checks secret.name)}
                  printf '%s' "$value" | ${lib.escapeShellArgs secret.store} \
                      || fail "Cannot store $name."
                  ;;
            '') storable}
            *) fail "Unknown secret $name. Use: ''${secret_names[*]}." ;;
        esac
    }

    ${builtins.readFile ./provision.sh}
  '';
}
