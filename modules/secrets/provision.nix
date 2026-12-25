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
  secretChoices = "${lib.concatStringsSep ", " storableNames}.";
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

    secret_choices=${lib.escapeShellArg secretChoices}
    known_secret() {
        case $1 in
            ${lib.concatMapStringsSep " | " lib.escapeShellArg storableNames}) return 0 ;;
            *) return 1 ;;
        esac
    }

    store_secret() {
        case $1 in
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

    ${builtins.readFile ./provision.sh}
  '';
}
