{ lib, pkgs }:
let
  inherit (lib) mkOption types;
  bws = import ../packages/bws/package.nix { inherit pkgs; };
  runtimeInputs = [
    bws
    pkgs.libsecret
    pkgs.jq
  ];
  functions = builtins.readFile ../packages/bws/secrets.sh;

  reference = types.submodule {
    options = {
      account = mkOption { type = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*"; };
      id = mkOption {
        type = types.strMatching "[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}";
      };
    };
  };

  load =
    variable: ref:
    if builtins.match "[A-Z][A-Z0-9_]*" variable == null || variable == "BWS_ACCESS_TOKEN" then
      throw "Invalid secret variable ${variable}"
    else
      ''
        ${variable}=$(get_secret ${ref.account} ${ref.id}) || exit 1
        export ${variable}
      '';
in
{
  inherit
    bws
    runtimeInputs
    functions
    reference
    load
    ;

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
      wrapper = pkgs.writeShellApplication {
        name = package.meta.mainProgram;
        bashOptions = [ ];
        inherit runtimeInputs;
        text = ''
          ${functions}
          program=${lib.getExe package}
          ${skip}

          profile=default
          ${select}
          case "$profile" in
              ${lib.concatStrings (lib.mapAttrsToList match named)}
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
