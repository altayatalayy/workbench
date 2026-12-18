{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (config.systemd.user) packages units;
  sources = pkgs.buildEnv {
    name = "workbench-unit-sources";
    paths = packages;
    pathsToLink = [ "/lib/systemd/user" ];
  };

  # Keep enablement links relative so they follow new generations without --force.
  installUnit = name: target: ''
    install -D --mode=0644 ${sources}/lib/systemd/user/${name} "$units/${name}"
    ${lib.optionalString (target != null) ''
      mkdir --parents "$units/${target}.wants"
      ln --symbolic ../${name} "$units/${target}.wants/${name}"
    ''}
  '';
in
{
  config.dotfiles.systemd = lib.mkIf (units != { }) (
    pkgs.runCommand "workbench-user-units" { } ''
      units="$out/.config/systemd/user"
      ${lib.concatMapAttrsStringSep "\n" installUnit units}
    ''
  );
}
