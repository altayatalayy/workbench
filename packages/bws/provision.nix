{
  pkgs,
  secrets,
  accounts,
}:
let
  inherit (pkgs) lib;
  provision = builtins.readFile ./provision.sh;
  ids = refs: lib.concatStringsSep " " (lib.unique (map (ref: ref.id) refs));

  ensure = account: refs: ''
    lookup_token ${account} >/dev/null || provision_account ${account} ${ids refs}
  '';
  rotate = account: refs: ''
    "${account}") provision_account ${account} ${ids refs} ;;
  '';
in
{
  hook = {
    after = [ ];
    runtimeEnv = { };
    runtimeInputs = secrets.runtimeInputs;
    secrets = { };
    text = ''
      ${secrets.functions}
      ${provision}

      install() {
          ${lib.concatStrings (lib.mapAttrsToList ensure accounts)}
      }

      update() { install; }
    '';
  };

  app = pkgs.writeShellApplication {
    name = "secret";
    bashOptions = [ ];
    inherit (secrets) runtimeInputs;
    text = ''
      ${builtins.readFile ../../lifecycle/common.sh}
      ${secrets.functions}
      ${provision}

      [[ $# == 2 && $1 == provision ]] || fail 'Usage: nix run .#secret -- provision ACCOUNT'
      case "$2" in
          ${lib.concatStrings (lib.mapAttrsToList rotate accounts)}
          *) fail "Unknown BWS account $2." ;;
      esac
    '';
  };
}
