{
  config,
  lib,
  utils,
  ...
}:
let
  scripts = lib.mapAttrs (
    name: check:
    lib.getExe (
      utils.program {
        name = "healthcheck-${name}";
        inherit (check) runtimeInputs;
        text = check.script;
        strict = true;
      }
    )
  ) config.healthchecks;

  userUnits = lib.partition (name: config.systemd.user.units.${name} != null) (
    builtins.attrNames config.systemd.user.units
  );
  systemFileUnits = map baseNameOf (
    builtins.attrNames (lib.filterAttrs (_: file: file.activation != null) config.systemFiles)
  );
in
{
  options.healthchecks =
    utils.omittable "Read-only scripts that fail when a package does not work. Null omits one."
      (lib.types.submodule { options = utils.scriptOptions; });

  config = {
    errors = utils.validateNames "healthcheck names" utils.identifier config.healthchecks;

    lifecycle.files.healthcheck = lib.getExe (
      utils.program {
        name = "workbench-healthcheck";
        text = ''
          ${lib.toShellVars {
            system_units = config.systemd.system.units;
            user_units = userUnits.right;
            idle_system_units = systemFileUnits;
            idle_user_units = userUnits.wrong;
            names = builtins.attrNames scripts;
            healthchecks = scripts;
          }}
          ${builtins.readFile ./healthchecks.sh}
        '';
      }
    );
  };
}
