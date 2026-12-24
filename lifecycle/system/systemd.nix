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

  # systemd enables a unit through a link in the directory of its target.
  installUnit =
    name: target:
    lib.genAttrs (
      [ ".config/systemd/user/${name}" ]
      ++ lib.optional (target != null) ".config/systemd/user/${target}.wants/${name}"
    ) (_: "${sources}/lib/systemd/user/${name}");
in
{
  options.systemd = {
    system.units = systemOptions.list "Units that apply enables and starts." unit;
    user = {
      packages = systemOptions.list "Packages with units in lib/systemd/user." types.package;
      units = mkOption {
        type = types.attrsOf (types.nullOr (types.strMatching "[a-zA-Z0-9_-]+[.]target"));
        default = { };
        description = "User unit names mapped to a target, or null for activation on demand.";
      };
    };
  };

  config.errors = systemOptions.validateNames "systemd units" unit units;

  config.checks = lib.mkIf (units != { }) [ "check_user_session" ];

  config.systemScript = ''
    ${builtins.readFile ./systemd.sh}
    ${lib.toShellVars {
      units = builtins.attrNames units;
      enabled_units = enabled.right ++ enabled.wrong;
    }}
  '';

  config.dotfiles.systemd = lib.mkIf (units != { }) (
    pkgs.linkFarm "workbench-user-units" (lib.concatMapAttrs installUnit units)
  );
}
