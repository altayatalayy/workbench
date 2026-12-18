{
  lib,
  pkgs,
  bws,
  keyring,
}:
let
  inherit (lib) types mkOption;
  account =
    name: refs:
    let
      ids = lib.unique (map (ref: ref.id) refs);
    in
    {
      check = "has_keyring_entry bws ${name}";
      prompt = "prompt_keyring bws ${name} validate_bws ${name} ${lib.concatStringsSep " " ids}";
    };
in
{
  type = types.submodule {
    options = {
      account = mkOption { type = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*"; };
      id = mkOption {
        type = types.strMatching "[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}";
      };
    };
  };
  runtimeInputs = keyring.runtimeInputs ++ [
    bws
    pkgs.jq
  ];
  scripts = keyring.scripts ++ [ ./secrets.sh ];
  get = ref: "read_bws ${ref.account} ${ref.id}";
  provision = refs: lib.mapAttrs account (lib.groupBy (ref: ref.account) refs);
}
