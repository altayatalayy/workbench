# Everything a guest needs to install a configuration without its checkout.
{ pkgs, evaluated }:
let
  inherit (pkgs) lib;
  inherit (evaluated.outputs) apps packages;

  keyringSecrets = lib.filter (
    secret: lib.hasPrefix "keyring/" secret.name
  ) evaluated.config.secretScripts.stores;
in
{
  initial = packages.default;
  "bin/gnome-keyring-daemon" = lib.getExe' pkgs.gnome-keyring "gnome-keyring-daemon";
  # The values only have to exist. Nothing in a VM logs in with them.
  "bin/fill-keyring" = pkgs.writeShellScript "fill-keyring" (
    "set -e -o pipefail\n"
    + lib.concatMapStrings (secret: ''
      printf dummy | ${lib.escapeShellArgs secret.store}
    '') keyringSecrets
  );
}
// lib.mapAttrs' (name: app: lib.nameValuePair "bin/${name}" app.program) (
  lib.getAttrs [ "apply" "check" "healthcheck" "uninstall" ] apps
)
