{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
{
  imports = [
    ./files.nix
    ./systemd.nix
    ./ubuntu.nix
  ];

  options.groups = utils.list "System groups that the user joins." (
    lib.types.strMatching "[a-z_][a-z0-9_-]*"
  );

  config.lifecycle = {
    checks = lib.mkBefore [
      "check_platform ${config.platform} ${pkgs.stdenv.hostPlatform.uname.processor}"
      "require_tools sudo"
    ];
    script = ''
      ${builtins.readFile ./host.sh}

      install_system() {
          install_system_packages
          ${utils.call "enable_units" config.systemd.system.units}
          ${utils.call "join_groups" config.groups}
      }
    '';
  };
}
