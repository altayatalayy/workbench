{
  config,
  pkgs,
  systemOptions,
  lib,
  ...
}:
let
  inherit (lib) mkOption types;
  unit = types.strMatching "[a-zA-Z0-9_@-]+[.](service|timer|socket|target|path)";
  inherit (config.systemd.user) packages units;
  # Start sockets first, so that services connect to them instead of starting their own servers.
  enabled = lib.partition (lib.hasSuffix ".socket") (
    builtins.attrNames (lib.filterAttrs (_: target: target != null) units)
  );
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
  options.systemd = {
    system.units = systemOptions.list unit;
    user = {
      packages = systemOptions.list types.package;
      units = mkOption {
        type = types.attrsOf (types.nullOr (types.strMatching "[a-zA-Z0-9_-]+[.]target"));
        default = { };
        description = "User unit names mapped to a target, or null for activation on demand.";
      };
    };
  };

  config.errors = systemOptions.validateNames "systemd units" unit units;

  config.preflight = lib.mkIf (units != { }) ''
    systemctl --user show-environment >/dev/null || fail 'Sign in to a systemd user session.'
  '';

  config.systemScript = ''
    ${builtins.readFile ./systemd.sh}
    ${lib.toShellVars {
      units = builtins.attrNames units;
      enabled_units = enabled.right ++ enabled.wrong;
    }}
  '';

  config.dotfiles.systemd = lib.mkIf (units != { }) (
    pkgs.runCommand "workbench-user-units" { } ''
      units="$out/.config/systemd/user"
      ${lib.concatMapAttrsStringSep "\n" installUnit units}
    ''
  );
}
